"""Plan a provisional signer-disjoint Slovo split. Emit aggregate evidence only."""

import argparse
import csv
import hashlib
import json
from collections import Counter, defaultdict
from pathlib import Path

from audit_slovo import ANNOTATIONS_SHA, CLIPS_SHA, ENTRIES_SHA, audit, course, table

VERSION = "slovo-split-v1"
PARTS = ("train", "test", "tuning")
TARGET = (70, 15, 15)
BACKGROUND = "no_event"
REFERENCES_SHA = "7687236498c0e7708c49e9c716dae77f338885d6ef402ee0b13c4a48ae41a935"
PILOT_SHA = "0858330d500841d9b9b44246a4e46514009ddf882717cf7e6d92dc2d818b3780"


def read_inputs(records, annotations, references):
    sources = course()
    clips = list(table(records / "Clips.csv", CLIPS_SHA))
    audit(sources, table(records / "Entries.csv", ENTRIES_SHA), clips)
    data = references.read_bytes()
    if hashlib.sha256(data).hexdigest() != REFERENCES_SHA:
        raise ValueError("Unexpected production reference revision")
    exposed = json.loads(data)
    exposed.extend(table(records / "Local.csv", PILOT_SHA))
    rows = list(table(annotations, ANNOTATIONS_SHA, "\t"))
    return sources, rows, clips, exposed


def group_signers(rows, clips, exposed):
    """Join signers across all labels before filtering to course positives and controls."""
    actors = {}
    labels = {}
    for row in rows:
        if row["train"] not in ("True", "False"):
            raise ValueError("Invalid source partition")
        prefix = "train/" if row["train"] == "True" else "test/"
        member = prefix + row["attachment_id"] + ".mp4"
        actor = row["user_id"].strip()
        if not actor or not row["attachment_id"] or member in actors or not row["text"]:
            raise ValueError("Invalid annotation")
        actors[member] = actor
        labels[member] = row["text"]

    # Equal byte length and CRC indicate a possible duplicate. Conservatively
    # co-locate both signers, even if the clips have different source labels.
    parent = {actor: actor for actor in actors.values()}

    def root(actor):
        while actor != parent[actor]:
            actor = parent[actor]
        return actor

    first = {}
    indexed = set()
    for row in clips:
        member = row["archiveMember"]
        if member in indexed or labels[member] != row["label"]:
            raise ValueError("Archive label mismatch")
        indexed.add(member)
        key = (int(row["bytes"]), row["crc32"].lower())
        if key[0] <= 0 or not key[1]:
            raise ValueError("Invalid archive fingerprint")
        actor = actors[member]
        a, b = root(actor), root(first.setdefault(key, actor))
        parent[max(a, b)] = min(a, b)

    if indexed != {m for m, label in labels.items() if label != BACKGROUND}:
        raise ValueError("Incomplete archive index")
    groups = {member: root(actor) for member, actor in actors.items()}
    locked = {groups[row["member"]] for row in exposed}
    return groups, locked, len(indexed) - len(first)


def balance(groups, locked):
    """Prefer coverage, then reduce class imbalance with deterministic local moves."""
    totals = sum(groups.values(), Counter())
    bins = [Counter() for _ in PARTS]
    support = [Counter() for _ in PARTS]
    assignment = {}
    for group in locked:
        assignment[group] = 0
        bins[0].update(groups[group])
        support[0].update(groups[group].keys())

    def cost(part, counts):
        missing = sparse = error = 0
        for label, n in counts.items():
            before = bins[part][label]
            after = before + n
            missing -= before == 0
            sparse -= support[part][label] == 1
            # Normalise by class size so background cannot dominate the objective.
            target = TARGET[part] * totals[label]
            change = (100 * after - target) ** 2 - (100 * before - target) ** 2
            error += change * 10000 // totals[label] ** 2
        return missing, sparse, error

    # Small groups first. Signers without course or background rows tie on all
    # objectives, defaulting to training. Other ties favour train, then test.
    pending = sorted(groups.keys() - locked, key=lambda g: (sum(groups[g].values()), g))
    for group in pending:
        part = min(range(len(PARTS)), key=lambda p: cost(p, groups[group]))
        bins[part].update(groups[group])
        support[part].update(groups[group].keys())
        assignment[group] = part

    for _ in range(20):
        changed = False
        for group in pending:
            before = assignment[group]
            bins[before].subtract(groups[group])
            support[before].subtract(groups[group].keys())
            after = min(range(len(PARTS)), key=lambda p: (cost(p, groups[group]), p != before))
            bins[after].update(groups[group])
            support[after].update(groups[group].keys())
            assignment[group] = after
            changed |= after != before
        if not changed:
            break
    return assignment


def plan(sources, rows, clips, exposed):
    """Return one partition per input row, plus a report safe for aggregate review."""
    labels = {value[0]: key for key, value in sources.items()}
    if not labels or len(labels) != len(sources) or BACKGROUND in labels:
        raise ValueError("Ambiguous target label")
    names = set(labels) | {BACKGROUND}
    owners, locked, repeated = group_signers(rows, clips, exposed)
    if not {s[2] for s in sources.values()} <= {r["member"] for r in exposed}:
        raise ValueError("Unprotected reference")
    groups = {g: Counter() for g in owners.values()}
    for owner, row in zip(owners.values(), rows):
        if row["text"] in names:
            groups[owner][row["text"]] += 1
    assigned = balance(groups, locked)
    split = tuple(PARTS[assigned[g]] for g in owners.values())
    actors = {}
    support = {part: defaultdict(set) for part in PARTS}
    counts = {part: Counter() for part in PARTS}
    for part, row in zip(split, rows):
        actor, label = row["user_id"].strip(), row["text"]
        if actors.setdefault(actor, part) != part:
            raise ValueError("Signer overlap")
        counts[part][label] += 1
        if label in names:
            support[part][label].add(actor)

    result = {}
    for part in PARTS:
        result[part] = {
            "signers_all_labels": list(actors.values()).count(part),
            "signers_course": len(set().union(*(support[part][label] for label in labels))),
            "course_clips": sum(counts[part][label] for label in labels),
            "by_class": {
                str(key): {"clips": counts[part][label], "signers": len(support[part][label])}
                for label, key in sorted(labels.items(), key=lambda pair: pair[1])
            },
            "no_event_signers": len(support[part][BACKGROUND]),
            "no_event": counts[part][BACKGROUND],
            "missing_classes": sorted(key for label, key in labels.items() if not counts[part][label]),
            "single_signer_classes": sorted(k for l, k in labels.items() if len(support[part][l]) == 1),
            "min_signers_per_class": min(len(support[part][label]) for label in labels),
        }
    return split, {
        "version": VERSION,
        "annotation_order_split_sha256": hashlib.sha256("\n".join(split).encode()).hexdigest(),
        "partitions": result,
        "reference_clips_locked": len({r["member"] for r in exposed}),
        "reference_groups_locked": len(locked),
        "signer_overlap": 0,
        "repeated_size_crc_pairs": repeated,
        "content_duplicates_verified": False,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("records", type=Path, help="Private dictionary Records directory")
    parser.add_argument("annotations", type=Path, help="Original Slovo annotations.csv")
    parser.add_argument("references", type=Path, help="Production comparison Clips.json")
    args = parser.parse_args()
    try:
        _, report = plan(*read_inputs(args.records, args.annotations, args.references))
    except (OSError, ValueError, KeyError, csv.Error) as exc:
        parser.exit(1, f"Split failed ({type(exc).__name__}). Check private metadata revisions.\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
