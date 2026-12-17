"""KAN-146 synthetic reference for adjudicated, continuous isolated-sign sessions.

This module accepts plain in-memory values and has no recorder or file import API.
Running the module evaluates only the bundled fictional example.
"""
import json
from bisect import bisect_right
from collections import Counter
from math import ceil
from pathlib import Path


VERSION = "isolated-attempts-v1"
CONTROLS = {"rest", "unrelated", "aborted", "unresolved"}


def require(condition):
    if not condition:
        raise ValueError("Invalid session or emission sequence")


def time_ms(value):
    return type(value) is int and value >= 0


def is_label(value):
    """An abstention must never increment the number of emitted IDs."""
    return (type(value) is str and bool(value.strip())
            and value.strip() not in {"unrecognized", "incomplete", "insufficient"})


def validate(session, events):
    """Reject ill-defined ownership before matching any prediction."""
    require(type(session) is dict and set(session) == {"version", "stop", "windows", "pairs"})
    require(session["version"] == VERSION and time_ms(session["stop"]))
    windows = session["windows"]
    require(type(windows) is list and windows)
    starts = []
    for row in windows:
        require(type(row) is dict and time_ms(row.get("start")))
        require(row["start"] > starts[-1] if starts else row["start"] == 0)
        starts.append(row["start"])
    stops = starts[1:] + [session["stop"]]
    for row, stop in zip(windows, stops):
        require(row["start"] < stop and type(row.get("kind")) is str)
        if row["kind"] in CONTROLS:
            require(set(row) == {"kind", "start"})
            continue
        require(row["kind"] == "complete" and set(row) == {
            "kind", "start", "onset_latest", "end_min", "end_max", "label"})
        require(all(time_ms(row[key]) for key in ("onset_latest", "end_min", "end_max")))
        require(row["start"] <= row["onset_latest"] < row["end_min"] <= row["end_max"] < session["stop"])
        require(is_label(row["label"]))
    # Pairs are annotated before scoring and refer to adjacent window indices.
    require(type(session["pairs"]) is list)
    previous_end = -1
    for i in session["pairs"]:
        require(type(i) is int and previous_end < i < len(windows) - 1)
        require(windows[i]["kind"] == windows[i + 1]["kind"] == "complete")
        previous_end = i + 1
    # A disputed boundary can straddle the next onset even after the
    # reviewers agree on the two occurrences. Never share an emission.
    for i, (row, stop) in enumerate(zip(windows, stops)):
        if row["kind"] == "complete" and row["end_max"] >= stop:
            require(i in session["pairs"])
            following = windows[i + 1]
            require(row["end_min"] <= following["onset_latest"])
            require(row["end_max"] < following["end_min"])
    require(type(events) is list)
    previous = -1
    for event in events:
        require(type(event) is dict and set(event) == {"at", "label"})
        at = event["at"]
        require(time_ms(at) and previous <= at < session["stop"])
        require(is_label(event["label"]))
        previous = at
    return starts, stops


def timing(row, at, budget):
    """Classify conservatively over the entire possible completion interval."""
    if at < row["onset_latest"]:
        return "ambiguous_onset"
    if at < row["end_min"]:
        return "early"
    if at > row["end_max"] + budget:
        return "late"
    if row["end_max"] <= at <= row["end_min"] + budget:
        return "timely"
    return "ambiguous_end_or_delay"


def percentile_bounds(delays, percentile):
    if not delays:
        return None
    index = ceil(len(delays) * percentile / 100) - 1
    return [sorted(column)[index] for column in zip(*delays)]


def score(session, events, budget):
    """Count each call once by emission time. No reordering or best-match search."""
    require(time_ms(budget))
    starts, stops = validate(session, events)
    buckets = [[] for _ in starts]
    for event in events:
        buckets[bisect_right(starts, event["at"]) - 1].append(event)

    attempts = {key: Counter() for key in ("full", "short")}
    controls = {key: Counter() for key in sorted(CONTROLS)}
    delays = []
    clean = set()
    windows = session["windows"]
    for i, (row, stop, calls) in enumerate(zip(windows, stops, buckets)):
        kind = row["kind"]
        if kind in controls:
            sheet = controls[kind]
            sheet["windows"] += 1
            sheet["ms"] += stop - row["start"]
            sheet["affected"] += bool(calls)
            sheet["calls"] += len(calls)
            continue

        # Freeze eligibility before examining the first call. The stop is exclusive.
        full = stop > row["end_max"] + budget
        sheet = attempts["full" if full else "short"]
        sheet["windows"] += 1
        if not calls:
            sheet["miss" if full else "censored"] += 1
            continue
        first = calls[0]
        at = first["at"]
        when = timing(row, at, budget)
        correct = first["label"] == row["label"]
        sheet[when] += 1
        sheet["wrong_id"] += not correct
        sheet["extra"] += len(calls) - 1
        if correct and when == "timely":
            sheet["hit"] += 1
            sheet["clean"] += len(calls) == 1
            if len(calls) == 1:
                clean.add(i)
            if full:
                delays.append((at - row["end_max"], at - row["end_min"]))

    pairs = {"same": Counter(), "different": Counter()}
    for i in session["pairs"]:
        family = "same" if windows[i]["label"] == windows[i + 1]["label"] else "different"
        pairs[family]["windows"] += 1
        pairs[family]["both_clean"] += i in clean and i + 1 in clean

    rest = controls["rest"]
    return {
        "attempts": {k: dict(v) for k, v in attempts.items()},
        "pairs": {k: dict(v) for k, v in pairs.items()},
        "controls": {k: dict(v) for k, v in controls.items()},
        "rest_calls_per_minute": rest["calls"] * 60000 / rest["ms"] if rest["ms"] else None,
        "full_hit_delay_ms": {f"p{q}": percentile_bounds(delays, q) for q in (50, 95)},
    }


if __name__ == "__main__":
    fixture = json.loads(Path(__file__).with_name("fictional.json").read_text(encoding="utf-8"))
    print(json.dumps(score(**fixture), indent=2, sort_keys=True))
