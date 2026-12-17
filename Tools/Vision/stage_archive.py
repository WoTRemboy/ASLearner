"""Optionally prepare KAN-100 staging inputs from an existing local Slovo ZIP."""

import argparse
import csv
import os
import zlib
from pathlib import Path
from zipfile import BadZipFile, ZipFile

import cohort


def unpack(records, annotations, references, archive, destination):
    cohort.check_path(destination.parent, directory=True)
    if (not destination.is_absolute() or destination.parent.stat().st_mode & 0o077
            or any(p.name == ".git" or os.path.lexists(p / ".git") for p in destination.parents)):
        raise ValueError("Use a private directory outside Git")
    for path in (archive, records / "Entries.csv", records / "Clips.csv", records / "Local.csv",
                 annotations, references):
        cohort.check_path(path)
    data = cohort.sl.read_inputs(records, annotations, references)
    parts, report = cohort.sl.plan(*data)
    if report["annotation_order_split_sha256"] != cohort.SPLIT_SHA or report["signer_overlap"]:
        raise ValueError("Split mismatch")
    destination.mkdir(mode=0o700)
    videos = destination / "video"
    videos.mkdir(mode=0o700)
    members = destination / "members.json"
    with ZipFile(archive) as source:
        metadata = [dict(path=f.filename, size=f.file_size, crc32=f"{f.CRC:08x}")
                    for f in source.infolist() if f.filename.lower().endswith(".mp4")]
        with members.open("xb") as output:
            output.write(cohort.canonical(metadata))
        selected = cohort.select(data, parts, cohort.checked_members(members, data[2]))
        # Never extract a supplied member path. Only touch selected development bytes.
        for clip, (row, part, _, _, _) in selected.items():
            if part not in ("train", "tuning"):
                raise ValueError("Unexpected selection")
            name = ("train/" if row["train"] == "True" else "test/") + row["attachment_id"] + ".mp4"
            with (videos / (clip + ".mp4")).open("xb") as target:
                target.write(source.read(name))
    return cohort.stage(records, annotations, references, members, videos, destination / "entries.json")


if __name__ == "__main__":
    parser = cohort.Parser(description=__doc__)
    for arg in ("records", "annotations", "references", "archive", "destination"):
        parser.add_argument(arg, type=Path)
    os.umask(0o077)
    try:
        print(cohort.canonical(unpack(**vars(parser.parse_args()))).decode())
    except (OSError, ValueError, LookupError, TypeError, csv.Error, RecursionError,
            RuntimeError, BadZipFile, EOFError, zlib.error):
        parser.exit(1, "Archive staging failed. Discard incomplete output.\n")
