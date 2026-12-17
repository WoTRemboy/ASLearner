"""Run one preregistered, aggregate-only evaluation. No training or calibration."""

import argparse
import csv
import io
import json
import os
import platform
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import metrics
import windows
from train import COHORT, SPLIT, check, digest, encode, local, read, unique

TEST = "d925a4c6decf5a3c9b46d812c986770071cd0ee912b69667b30bc10566683df6"
OVERLAP = "8b18d62eeb9475ddd3800da6b87eea21da5ec99ad1df602e64bf89bdbc0b9cf0"
MODEL = "1c3b62a8568ab4719ca2f14ae0495df5a254f720a5910e2e81c426f297683210"
FEATURES = "cce303feeddedc6aec0252844610283e11c2ca88fea8ead5d2f94d961a8746fd"
PAIRS = "25d633f168806d50f6654288eb0d41cd338558f461be120488bfd784f6667be5"
CODE = {"temporal.py": "eb89c317db59769bad085f6067bb13ddb1656d0d5712f8866498d74dacd94f75",
        "windows.py": "4005c820d3ebe4879f851edbd6a5a7da8ad16d28141f0742c12860ac0b09608e",
        "train.py": "f50903fd4781dc2337593663b5a4155b3a60e397f67aa7cff766038db95d8f06"}

DETECTOR = {
    "Signals.swift": "5dc7d3c20da7d445320d466e7eb218e84601028562dc576a01f4163735853253",
    "Extract.swift": "51d19b44eca7339f5ef5c42ff2db9892ef459e9a926f85c2eaa8cae0db1883a1",
    "Development.swift": "9b871ff88011539ea271b814bdd51e0054bf1a761e21ea6c147504dde0765630",
    "Holdout.swift": "4c4fec0dae295183a3e1f24f2955309eee9ce70a4d4946f24d868d96ad891265",
    "Overlap.swift": "78187f27c11e48593394cb7e1631e0627e680f9447d710547e355fe622ddd201",
}


def prerequisites(rows, pairs):
    check(len(pairs) == 33 and sum(len(d) for d in pairs.values()) == 52)
    check(sum(r["label"] in pairs for r in rows) == 81)
    check(sum(r["label"] == "no_event" for r in rows) == 50)
    check(len({r["signer"] for r in rows if r["label"] != "no_event"}) == 39)
    check(len({r["signer"] for r in rows}) == 46)
    check(sum(r["frames"] for r in rows) == 8133)
    folder = Path(__file__).resolve().parents[1] / "Landmarks"
    for name, expected in DETECTOR.items():
        check(digest(read(folder / name, 1 << 20)) == expected)


def frozen(folder):
    local(folder)
    for name, expected in CODE.items():
        check(digest(read(Path(__file__).with_name(name), 1 << 20)) == expected)
    payload = read(folder / "checkpoint.json", 4 << 20)
    report = read(folder / "report.json", 2 << 20)
    check(digest(payload) == MODEL and digest(report).encode() == read(folder / "COMPLETE", 64))
    checkpoint = json.loads(payload, object_pairs_hook=unique)
    evidence = json.loads(report, object_pairs_hook=unique)
    experiment = evidence["experiment"]
    check(evidence["checkpointSHA"] == experiment["checkpoint_sha256"] == MODEL)
    check(evidence["sourceSHA"] == CODE and evidence["cohortSHA"] == COHORT)
    check(evidence["splitSHA"] == SPLIT and evidence["featureSHA"] == FEATURES)
    check(experiment["thresholds"] == checkpoint["thresholds"] and checkpoint["seed"] == 101)
    check(experiment["labels"] == checkpoint["labels"] and len(checkpoint["labels"]) == 50)
    check(digest(encode(experiment["confusion"])) == PAIRS)
    return checkpoint, experiment["confusion"]


def decode(row, record):
    """Reconstruct the original grid independently. The fit loader still rejects test rows."""
    check(record["schema"] == windows.SCHEMA and record["provisional"] is True)
    check(record["splitSHA"] == SPLIT and record["partition"] == row["partition"] == "test")
    check(record["sourceSHA"] == row["sha256"])
    data = record["timeline"]
    samples, blocks = data["samples"], data["windows"]
    check(isinstance(samples, list) and len(samples) == row["frames"] > 0)
    step, width = windows.STEP_US, windows.WIDTH
    nearest, frames = {}, []
    previous = -1
    for i, sample in enumerate(samples):
        t = sample["timeUS"]
        check(type(t) is int and previous < t < 60_000_000 and (i or t == 0))
        previous = t
        frames.append(windows.frame(sample["signals"]))
        tick = (t + step // 2) // step
        distance = (abs(tick * step - t), i)
        nearest[tick] = min(nearest.get(tick, distance), distance)
    expected = [[None] * width for _ in range(max(nearest) // width + 1)]
    for tick, (_, index) in nearest.items():
        expected[tick // width][tick % width] = index
    check(blocks == expected and all(i is None or type(i) is int for b in blocks for i in b))
    return [tuple(frames[i] if i is not None else None for i in b) for b in blocks]


def eligible(rows):
    check(len(rows) == 181 and rows[11]["frames"] == 98 and rows[11]["label"] != "no_event")
    return rows[:11] + rows[12:], rows[11]


def records(root, rows):
    rows, unavailable = eligible(rows)
    for lane in range(4):
        folder = root / str(lane)
        local(folder)
        check({p.name for p in folder.iterdir()} == {r["sha256"] + ".json" for r in rows[lane::4]})
    for i, row in enumerate(rows):
        path = root / str(i % 4) / (row["sha256"] + ".json")
        sequence = decode(row, json.loads(read(path, 16 << 20), object_pairs_hook=unique))
        yield row["label"], row["signer"], row["sha256"], sequence
    yield unavailable["label"], unavailable["signer"], unavailable["sha256"], None


def inputs(stage, labels):
    local(stage)
    local(stage / "video")
    check(digest(read(stage / "overlap.json", 1024)) == OVERLAP)
    payload = read(stage / "test.json", 1 << 20)
    check(digest(payload) == TEST)
    rows = json.loads(payload, object_pairs_hook=unique)
    check(len(rows) == len(set(r["sha256"] for r in rows)) == 181)
    check(all(r["partition"] == "test" for r in rows))
    check({r["label"] for r in rows} == set(labels) | {"no_event"})
    check({p.name for p in (stage / "video").iterdir()} == {r["clip"] + ".mp4" for r in rows})
    return rows


def table(summary):
    columns = summary["labels"] + ["unrecognized", "insufficient"]
    output = io.StringIO()
    writer = csv.writer(output, lineterminator="\n")
    writer.writerow(["source", "support", "signers", "recall", "coverage", "misses"]
                    + ["predicted_" + k for k in columns])
    for source in summary["labels"]:
        r = summary["per_class"][source]
        counts = summary["confusion"][source]
        check(sum(counts.values()) == r["total"] and counts[source] == r["correct"])
        writer.writerow([source, r["total"], r["signers"], r["recall"], r["coverage"], r["misses"]]
                        + [counts[k] for k in columns])
    return output.getvalue().encode()


def run(checkpoint_dir, stage, binary):
    model, pairs = frozen(checkpoint_dir)
    rows = inputs(stage, model["labels"])
    check(binary.is_absolute() and binary.is_file() and not binary.is_symlink())
    output = stage / "result"
    check(not output.exists())
    prerequisites(rows, pairs)
    worker = digest(read(binary, 8 << 20))
    with tempfile.TemporaryDirectory(dir=stage) as tmp:
        root = Path(tmp)

        def process(lane):
            subprocess.run([binary, stage / "test.json", stage / "video", root / str(lane), str(lane)],
                           check=True)

        with ThreadPoolExecutor(max_workers=4) as pool:
            list(pool.map(process, range(4)))
        # Finish every decode and verify all source bindings before any prediction.
        attempts = list(records(root, rows))
        check(digest(read(binary, 8 << 20)) == worker)
        check(len(attempts) == 181 and sum(a[3] is None for a in attempts) == 1)
        output.mkdir(mode=0o700)
        summary = metrics.evaluate(model, attempts, pairs)
    check(summary["total"] == 181 and summary["positive"]["total"] == 131)
    check(summary["controls"]["no_event"]["total"] == 50 and summary["challenge"]["total"] == 81)
    grid = table(summary)
    result = encode(dict(model=MODEL, test=TEST, overlap=OVERLAP, split=SPLIT, pairs=PAIRS,
                         workerSHA=worker, detector=DETECTOR, system=platform.mac_ver()[0],
                         python=platform.python_version(), matrixSHA=digest(grid), counts=summary))
    for name, contents in (("matrix.csv", grid), ("report.json", result),
                           ("COMPLETE", digest(result).encode())):
        with (output / name).open("xb") as out:
            out.write(contents)
    print("Aggregate report SHA-256", digest(result))


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected a private checkpoint directory, screened inputs and local executable.")

    parser = Parser(description=__doc__)
    for arg in ("checkpoint_dir", "stage", "binary"):
        parser.add_argument(arg, type=Path)
    os.umask(0o077)
    try:
        run(**vars(parser.parse_args()))
    except (OSError, ValueError, LookupError, TypeError, ArithmeticError, RecursionError,
            subprocess.CalledProcessError):
        parser.exit(1, "Evaluation stopped. Check the run record before any retry.\n")
