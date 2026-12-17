"""Stage private Slovo development entries from a frozen, signer-disjoint split."""

import argparse
import csv
import hashlib
import json
import os
import zlib
from collections import Counter
from pathlib import Path

import split_slovo as sl

SPLIT_SHA = "ada54b4efb95a9f3ce56418db92039a7ec0fa718138255e4c831bde6483abe3d"
MEMBERS_SHA = "0c1b81bc8dd0684cbebd0f0bf486ef22256f32f589c28517ba9cb24ddd4812e9"
CANDIDATES_SHA = "ae06824bc3d7ae4cb7003869ade25d16c16ae17bd9e7accb9c7cd9f2a2196c34"

COHORT_SHA = "4ed2b9617cef90a4b1b04444f4da7f578bb64178715493fdbcca50a185c74590"
# Zero-based offsets in the digest-pinned, unique candidate list. AVFoundation
# completed these training tracks with fewer frames than the source table.
INCOMPLETE = (211, 594, 1141, 1153)


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":")).encode()


def sha(data):
    return hashlib.sha256(data).hexdigest()


def alias(value):
    return sha(("development-v1:" + value).encode())


def check_path(path, directory=False):
    if ".." in path.parts or any(p.is_symlink() for p in path.absolute().parents):
        raise ValueError("Unsafe ancestor")
    if path.is_symlink() or not (path.is_dir() if directory else path.is_file()):
        raise ValueError("Expected a regular input")


def checked_members(path, clips):
    """Pin exactly the member metadata used, ignoring ZIP compression details."""
    raw = json.loads(path.read_bytes())
    items = sorted((m["path"], m["size"], m["crc32"]) for m in raw)
    if sha(canonical(items)) != MEMBERS_SHA:
        raise ValueError("Unexpected central directory")
    index = {name: (size, crc) for name, size, crc in items}
    if len(index) != len(items):
        raise ValueError("Duplicate member")
    for clip in clips:
        if index[clip["archiveMember"]] != (int(clip["bytes"]), clip["crc32"].lower()):
            raise ValueError("Inconsistent archive metadata")
    return index


def select(data, parts, index):
    sources, rows, clips, exposed = data
    labels = {value[0]: str(key) for key, value in sources.items()}
    labels[sl.BACKGROUND] = sl.BACKGROUND
    groups, locked, _ = sl.group_signers(rows, clips, exposed)
    if groups.keys() != index.keys() or len(parts) != len(rows):
        raise ValueError("Incomplete input")
    repeats = Counter(index.values())
    owners, fingerprints, selected = {}, {}, {}
    # group_signers returns archive paths in source annotation order.
    for n, (name, row, part) in enumerate(zip(groups, rows, parts)):
        group, fingerprint = groups[name], index[name]
        if (part not in sl.PARTS or owners.setdefault(group, part) != part
                or (group in locked and part != "train")
                or fingerprints.setdefault(fingerprint, part) != part):
            raise ValueError("Partition leakage")
        label = labels.get(row["text"])
        # Include duplicate candidates across all development labels for SHA checks.
        if part in ("train", "tuning") and (label is not None or repeats[fingerprint] > 1):
            selected[f"{n:05d}"] = (row, part, group, label, fingerprint)
    return selected


def verify(selected, videos):
    expected = {clip + ".mp4" for clip in selected}
    if {p.name for p in videos.iterdir()} != expected:
        raise ValueError("Unexpected video inventory")
    seen, entries = {}, []
    for clip, (row, part, group, label, (size, crc)) in selected.items():
        path = videos / (clip + ".mp4")
        if path.is_symlink() or not path.is_file() or path.stat().st_size != size:
            raise ValueError("Invalid video")
        raw = path.read_bytes()
        if len(raw) != size or f"{zlib.crc32(raw):08x}" != crc:
            raise ValueError("Corrupt video")
        digest = sha(raw)
        identity = (part, row["user_id"], label)
        if digest in seen:
            if seen[digest] != identity:
                raise ValueError("Conflicting duplicate")
            continue
        seen[digest] = identity
        if label is None:
            continue
        length = float(row["length"])
        if not 1 <= length < 1500 or not length.is_integer():
            raise ValueError("Invalid frame count")
        entries.append(dict(clip=clip, frames=int(length), sha256=digest, partition=part,
                            signer=alias(row["user_id"]), group=alias(group), label=label))
    return entries


def stage(records, annotations, references, members, videos, output):
    check_path(output.parent, directory=True)
    if (output.parent.stat().st_mode & 0o077 or output.name != "entries.json" or output.exists() or output.is_symlink()
            or any(p.name == ".git" or os.path.lexists(p / ".git")
                   for p in output.absolute().parents)):
        raise ValueError("Choose a new private destination outside Git")
    check_path(videos, directory=True)
    for source in (records / "Entries.csv", records / "Clips.csv", records / "Local.csv",
                   annotations, references, members):
        check_path(source)
    data = sl.read_inputs(records, annotations, references)
    parts, report = sl.plan(*data)
    if report["annotation_order_split_sha256"] != SPLIT_SHA or report["signer_overlap"]:
        raise ValueError("Split mismatch")
    selected = select(data, parts, checked_members(members, data[2]))
    candidates = verify(selected, videos)
    if (sha(canonical(candidates)) != CANDIDATES_SHA
            or any(candidates[i]["partition"] != "train" for i in INCOMPLETE)):
        raise ValueError("Development candidates changed")
    entries = [r for i, r in enumerate(candidates) if i not in INCOMPLETE]
    payload = canonical(entries)
    if sha(payload) != COHORT_SHA:
        raise ValueError("Unexpected development cohort")
    with os.fdopen(os.open(output, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "wb") as file:
        file.write(payload)
    return {"checked": len(selected), "entries": len(entries),
            "frames": sum(r["frames"] for r in entries),
            "partitions": Counter(r["partition"] for r in entries)}


class Parser(argparse.ArgumentParser):
    def error(self, message):
        super().error("Expected positional paths. See --help.")


def main(argv=None):
    parser = Parser(description=__doc__)
    for name in ("records", "annotations", "references", "members", "videos", "output"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args(argv)
    try:
        report = stage(**vars(args))
    except (OSError, ValueError, LookupError, TypeError, csv.Error, RecursionError) as exc:
        parser.exit(1, f"Staging failed ({type(exc).__name__}). Check private inputs and destination.\n")
    print(json.dumps(report, sort_keys=True))


if __name__ == "__main__":
    main()
