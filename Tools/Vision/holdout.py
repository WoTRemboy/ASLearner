"""Check the frozen KAN-102 inventory and screen all known exposures before scoring."""

import csv
import json
import os
import subprocess
import tempfile
from pathlib import Path
from zipfile import ZipFile, BadZipFile

import cohort
import split_slovo as sl

INVENTORY = "4b34d66941bd7f29a9bce2a4ea4beab5d83143fe399e0bd88686098ea4c5bdfb"
VOCABULARY = "24c274393b5b48a9dd7f885cce6f5517ff3853e452b819489b9c6a4b1c002013"
TEST = "d925a4c6decf5a3c9b46d812c986770071cd0ee912b69667b30bc10566683df6"
EXPOSURES = "bdcbebe939e59a830c935d792ee48a7292acf6553dcc88035f946e3e28aa6663"


def check(ok):
    if not ok:
        raise ValueError("Invalid evaluation input")


def selection(data, parts, index):
    sources, rows, clips, exposed = data
    labels = {v[0]: str(k) for k, v in sources.items()}
    check(cohort.sha(cohort.canonical({v: k for k, v in labels.items()})) == VOCABULARY)
    labels[sl.BACKGROUND] = sl.BACKGROUND
    # This also checks signer groups, production locks and all size/CRC collisions.
    dev = cohort.select(data, parts, index)
    groups = sl.group_signers(rows, clips, exposed)[0]
    reference = {r["member"]: r["sha256"] for r in exposed}
    check(len(reference) == 104 and all(reference[r["member"]] == r["sha256"] for r in exposed))
    held, extra, pins, inventory = {}, {}, {}, []
    for i, (name, row, part) in enumerate(zip(groups, rows, parts)):
        key = f"{i:05d}"
        if name in reference:
            check(part == "train")
            pins[key] = reference[name]
            if key not in dev:
                extra[key] = (row, part, groups[name], None, index[name])
        if part == "test" and row["text"] in labels:
            label = labels[row["text"]]
            held[key] = (row, part, groups[name], label, index[name])
            inventory.append([i, label, int(float(row["length"])), index[name]])
    check(cohort.sha(cohort.canonical(inventory)) == INVENTORY)
    check((len(dev), len(extra), len(held), len(pins)) == (1221, 4, 181, 104))
    return {"dev": dev, "extra": extra, "holdout": held}, pins


def unpack(archive, root, selections):
    for part, selected in selections.items():
        folder = root / part
        folder.mkdir(mode=0o700)
        for key, (row, _, _, _, _) in selected.items():
            name = ("train/" if row["train"] == "True" else "test/") + row["attachment_id"] + ".mp4"
            with (folder / (key + ".mp4")).open("xb") as dest:
                dest.write(archive.read(name))


def inventory(records, annotations, references, root, archive=None):
    data = sl.read_inputs(records, annotations, references)
    parts, report = sl.plan(*data)
    check(report["annotation_order_split_sha256"] == cohort.SPLIT_SHA and not report["signer_overlap"])
    members = root / "meta" / "members.json"
    if archive:
        members.parent.mkdir(mode=0o700)
        meta = [dict(path=f.filename, size=f.file_size, crc32=f"{f.CRC:08x}")
                for f in archive.infolist() if f.filename.lower().endswith(".mp4")]
        with members.open("xb") as out:
            out.write(cohort.canonical(meta))
    cohort.check_path(members)
    index = cohort.checked_members(members, data[2])
    selected, pins = selection(data, parts, index)
    if archive:
        unpack(archive, root, selected)
    entries = {}
    for part, subset in selected.items():
        cohort.check_path(root / part, directory=True)
        entries[part] = cohort.verify(subset, root / part)
    check(cohort.sha(cohort.canonical(entries["dev"])) == cohort.CANDIDATES_SHA)
    dev = [r for i, r in enumerate(entries["dev"]) if i not in cohort.INCOMPLETE]
    check(cohort.sha(cohort.canonical(dev)) == cohort.COHORT_SHA)
    rows = entries["holdout"]
    check(len(rows) == 181 and all(r["partition"] == "test" for r in rows))
    check(cohort.sha(cohort.canonical(rows)) == TEST)
    return selected, pins, rows


def bound_inputs(root, selected, pins, rows, directory):
    """Read all originals, including development exclusions and off-course references."""
    sources = {r["sha256"] for r in rows}
    check(len(sources) == len(rows))
    audit = []
    for part, subset in selected.items():
        for key, (_, assignment, _, _, _) in subset.items():
            source = root / part / (key + ".mp4")
            cohort.check_path(source)
            digest = cohort.sha(source.read_bytes())
            check((digest in sources) == (assignment == "test"))
            check(key not in pins or pins[key] == digest)
            audit.append(dict(clip=key, sha256=digest, partition=assignment))
            os.link(source, directory / source.name)
    check(cohort.sha(cohort.canonical(audit)) == EXPOSURES)
    return audit


def screen(binary, root, selected, pins, rows, scratch):
    manifest = scratch / "audit.json"
    videos = scratch / "media"
    videos.mkdir(mode=0o700)
    audit = bound_inputs(root, selected, pins, rows, videos)
    manifest.write_bytes(cohort.canonical(audit))
    result = json.loads(subprocess.check_output([binary, manifest, videos]))
    check(result == dict(developmentClips=1225, testClips=181, crossPairs=1225*181,
                         withinTestPairs=181*90, crossFlagged=0, withinTestFlagged=0, flagged=0))
    return result


def stage(records, annotations, references, source, binary, output):
    for f in (records / "Entries.csv", records / "Clips.csv", records / "Local.csv",
              annotations, references, binary):
        cohort.check_path(f)
    cohort.check_path(output.parent, directory=True)
    check(output.is_absolute() and not output.parent.stat().st_mode & 0o077)
    check(not any(p.name == ".git" or os.path.lexists(p / ".git") for p in output.parents))
    output.mkdir(mode=0o700)
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        scratch = Path(tmp)
        if source.is_file():
            cohort.check_path(source)
            root = scratch
            with ZipFile(source) as archive:
                parts, pins, rows = inventory(records, annotations, references, root, archive)
        else:
            cohort.check_path(source, directory=True)
            root = source
            parts, pins, rows = inventory(records, annotations, references, root)
        result = screen(binary, root, parts, pins, rows, scratch)
        # Hard links require the same private volume. No video is written under Git.
        videos = output / "video"
        videos.mkdir(mode=0o700)
        for r in rows:
            name = r["clip"] + ".mp4"
            os.link(root / "holdout" / name, videos / name)
    (output / "overlap.json").write_bytes(cohort.canonical(result))
    (output / "test.json").write_bytes(cohort.canonical(rows))
    return result


if __name__ == "__main__":
    parser = cohort.Parser(description=__doc__)
    for arg in ("records", "annotations", "references", "source", "binary", "output"):
        parser.add_argument(arg, type=Path)
    os.umask(0o077)
    try:
        print(cohort.canonical(stage(**vars(parser.parse_args()))).decode())
    except (OSError, ValueError, LookupError, TypeError, csv.Error, RuntimeError, BadZipFile,
            EOFError, subprocess.CalledProcessError):
        parser.exit(1, "Evaluation staging failed. Discard incomplete output.\n")
