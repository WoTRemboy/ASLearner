"""Offline Slovo split audit for the Maya course. Only aggregate counts leave memory."""

import argparse
import csv
import hashlib
import io
import json
from collections import Counter
from pathlib import Path

MAYA = Path(__file__).resolve().parents[2] / "ASLearner/Resources/Maya"
# RSL-Dictionary draft 1 exports and the original Slovo annotation table.
ENTRIES_SHA = "abd13b300a52d2d9efe46d425c56681afa0b6e46e6a21eb23fa9f468f503628f"
CLIPS_SHA = "0d3e55cc4cd08117d64d0d441013c195065b89128294029e43d0b2eaeb40f9a1"
ANNOTATIONS_SHA = "8e5595d6431974dd7e93ad21f41dec0401c0e8686bcafbdc093c5edebbdfba49"


def table(path, digest, delimiter=","):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError("Unexpected metadata revision")
    return csv.DictReader(io.StringIO(data.decode("utf-8-sig")), delimiter=delimiter)


def course():
    sources = {}
    credits = (MAYA / "MayaCredits.txt").read_text(encoding="utf-8")
    for line in credits.splitlines():
        if line.endswith(".mp4"):
            label, take, member = (field.strip() for field in line.split("·"))
            class_id = int(take.split("-")[0])
            if class_id in sources:
                raise ValueError("Duplicate course class")
            sources[class_id] = (label, take, member)
    if len(sources) != 50 or {v[1] for v in sources.values()} != {p.stem for p in MAYA.glob("*.gif")}:
        raise ValueError("Check the 50 credited course examples")
    return sources


def audit(sources, entries, clips):
    selected = {int(e["classIndex"]): e for e in entries if int(e["classIndex"]) in sources}
    selected_ids = {e["id"] for e in selected.values()}
    counts = Counter()
    members = {}
    for clip in clips:
        if clip["id"] in selected_ids:
            member = clip["archiveMember"]
            if member in members:
                raise ValueError("Duplicate source recording")
            members[member] = (clip["id"], clip["label"], clip["split"])
            counts[clip["id"], clip["split"]] += 1
    for class_id, (label, _, member) in sources.items():
        entry = selected[class_id]
        if entry["label"] != label or members.get(member) != (entry["id"], label, "train"):
            raise ValueError("Credited source must match its class and training take")
        if counts[entry["id"], "train"] != 15 or counts[entry["id"], "test"] != 5:
            raise ValueError("Unexpected class coverage")
    signers = [int(e["signerCount"]) for e in selected.values()]
    return {
        "credited_training_examples": len(sources),
        "indexed_clips": len(members),
        "train": sum(n for (_, split), n in counts.items() if split == "train"),
        "test": sum(n for (_, split), n in counts.items() if split == "test"),
        "signers_per_class_range": [min(signers), max(signers)],
        "classes_within_label_overlap": sorted(
            k for k, e in selected.items() if int(e["overlappingSignerCount"]) > 0
        ),
        "cross_label_check": None,
    }


def screen_holdout(sources, rows):
    """Exclude every signer seen in any training class, including background."""
    by_label = {label: k for k, (label, _, _) in sources.items()}
    training = set()
    test = []
    for row in rows:
        signer = row["user_id"].strip()
        if not signer or row["train"] not in ("True", "False"):
            raise ValueError("Missing signer or invalid source split")
        if row["train"] == "True":
            training.add(signer)
        elif row["text"] in by_label or row["text"] == "no_event":
            test.append((signer, row["text"]))
    retained = Counter(label for signer, label in test if signer not in training)
    return {
        "overlapping_signers": len(training.intersection(signer for signer, _ in test)),
        "remaining_course_test_clips": sum(retained[label] for label in by_label),
        "classes_without_candidates": sorted(k for label, k in by_label.items() if not retained[label]),
        "remaining_no_event_controls": retained["no_event"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("records", type=Path, help="Private RSL-Dictionary/Records directory")
    parser.add_argument("--annotations", type=Path, help="Original Slovo annotations.csv")
    args = parser.parse_args()
    try:
        sources = course()
        report = audit(sources, table(args.records / "Entries.csv", ENTRIES_SHA),
                       table(args.records / "Clips.csv", CLIPS_SHA))
        if args.annotations:
            rows = table(args.annotations, ANNOTATIONS_SHA, "\t")
            report["cross_label_check"] = screen_holdout(sources, rows)
    except (OSError, ValueError, KeyError, csv.Error) as exc:
        # Avoid printing private paths, source rows or participant identifiers.
        parser.exit(1, f"Audit failed ({type(exc).__name__}). Check the metadata revision and course.\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
