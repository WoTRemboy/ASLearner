"""Fit a provisional isolated-sign model on a complete local KAN-100 development export."""

import argparse
import hashlib
import json
import os
import platform
import subprocess
from pathlib import Path

from windows import Assignment, SCHEMA, validate_assignments, windows

COHORT = "4ed2b9617cef90a4b1b04444f4da7f578bb64178715493fdbcca50a185c74590"
SPLIT = "ada54b4efb95a9f3ce56418db92039a7ec0fa718138255e4c831bde6483abe3d"


def check(ok):
    if not ok:
        raise ValueError("Invalid development bundle")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def encode(obj):
    return json.dumps(obj, allow_nan=False, separators=(",", ":"), sort_keys=True).encode()


def unique(pairs):
    obj = dict(pairs)
    check(len(obj) == len(pairs))
    return obj


def local(path):
    """Use an absolute private directory outside any worktree. Reject symlinked ancestors."""
    check(path.is_absolute() and path.resolve() == path)
    check(all(not (p / ".git").exists() for p in (path, *path.parents)))
    check(path.is_dir() and path.stat().st_mode & 0o077 == 0)


def read(path, maximum):
    check(not path.is_symlink() and path.is_file() and path.stat().st_size <= maximum)
    return path.read_bytes()


def load_rows(data, pin):
    check(digest(data) == pin)
    rows = json.loads(data, object_pairs_hook=unique)
    check(rows and isinstance(rows, list))
    assignments = [Assignment(r["sha256"], r["signer"], r["partition"], r["label"]) for r in rows]
    validate_assignments(assignments)
    validate_assignments([a._replace(signer=r["group"]) for r, a in zip(rows, assignments)])
    check({a.part for a in assignments} == {"train", "tuning"})
    return list(zip(rows, assignments))


def verify(folder, rows, pin):
    """Bind each source to its exact sequence and reject partial or stale directories."""
    check({p.name for p in folder.iterdir()} == {"COMPLETE"} | {a.source + ".json" for _, a in rows})
    hashes = {}
    for _, a in rows:
        hashes[a.source] = digest(read(folder / (a.source + ".json"), 16 << 20))
    lines = [pin, SPLIT] + sorted(s + " " + h for s, h in hashes.items())
    marker = digest("\n".join(lines).encode())
    check(read(folder / "COMPLETE", 64) == marker.encode())
    return hashes, marker


def samples(folder, rows, hashes):
    for r, a in rows:
        raw = read(folder / (a.source + ".json"), 16 << 20)
        check(digest(raw) == hashes[a.source])
        sequence = json.loads(raw, object_pairs_hook=unique)
        check(len(sequence["timeline"]["samples"]) == r["frames"])
        yield a, windows(sequence, a, SPLIT)


def signature(sequence):
    """Eight evenly spaced observations in clip time. Ignore padded edges."""
    frames = [f for window in sequence for f in window]
    while frames and frames[-1] is None:
        frames.pop()
    if not frames:
        return {}
    result = {}
    for i in range(8):
        f = frames[round(i * (len(frames) - 1) / 7)]
        if f is not None:
            result.update({42 * i + j: pt for j, pt in enumerate(f[:42]) if pt is not None})
    return result


def screen(groups):
    """Reject possible cross-partition duplicates. Sparse pairs still need review."""
    pairs = sparse = flagged = 0
    for a in groups["train"]:
        for b in groups["tuning"]:
            pairs += 1
            shared = a.keys() & b.keys()
            if len(shared) < 50:
                sparse += 1
                continue
            limit = .005 * 2 * len(shared)
            for j in shared:
                limit -= abs(a[j][0] - b[j][0]) + abs(a[j][1] - b[j][1])
                if limit < 0:
                    break
            else:
                flagged += 1
    check(not flagged)
    return dict(pairs=pairs, sparse=sparse, flagged=flagged)


def save(folder, checkpoint, report):
    local(folder.parent)
    check(folder.name not in ("", ".", ".."))
    folder.mkdir(mode=0o700)
    data = encode(checkpoint)
    report["checkpointSHA"] = digest(data)
    summary = encode(report)
    for name, payload in (("checkpoint.json", data), ("report.json", summary),
                          ("COMPLETE", digest(summary).encode())):
        with (folder / name).open("xb") as stream:
            stream.write(payload)


def revision():
    try:
        return subprocess.check_output(["git", "rev-parse", "--verify", "HEAD"],
                                       cwd=Path(__file__).resolve().parent,
                                       text=True, stderr=subprocess.DEVNULL).strip()
    except (OSError, subprocess.CalledProcessError):
        return None


def run(manifest, folder, out):
    from temporal import train

    local(manifest.parent)
    local(folder)
    rows = load_rows(read(manifest, 2 << 20), COHORT)
    hashes, marker = verify(folder, rows, COHORT)
    groups = {"train": [], "tuning": []}
    for assignment, seq in samples(folder, rows, hashes):
        groups[assignment.part].append(signature(seq))
    screening = screen(groups)
    model, report = train(samples(folder, rows, hashes), seed=101)
    code = {name: digest(Path(__file__).with_name(name).read_bytes())
            for name in ("windows.py", "temporal.py", "train.py")}
    evidence = dict(schema=SCHEMA, screening=screening, splitSHA=SPLIT, cohortSHA=COHORT, featureSHA=marker,
                    sourceSHA=code, revision=revision(), python=platform.python_version(), platform=platform.system(),
                    machine=platform.machine(), provisional=True, seed=101, clips=len(rows),
                    frames=sum(row["frames"] for row, _ in rows), experiment=report)
    save(out, model, evidence)
    print(encode(dict(checkpointSHA=evidence["checkpointSHA"], screening=screening,
                      tuning=report["tuning"], thresholds=report["thresholds"])).decode())


if __name__ == "__main__":
    class Parser(argparse.ArgumentParser):
        def error(self, message):
            super().error("Expected a manifest, sequences and a new output directory.")

    parser = Parser(description=__doc__)
    for name in ("manifest", "sequences", "output"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    os.umask(0o077)
    try:
        run(args.manifest, args.sequences, args.output)
    except (OSError, ValueError, TypeError, KeyError, IndexError, ArithmeticError, RecursionError):
        parser.exit(1, "Training stopped. Verify private inputs and discard incomplete output.\n")
