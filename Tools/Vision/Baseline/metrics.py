"""Aggregate an isolated source-label evaluation. Input provenance is checked upstream."""
from collections import Counter

import temporal
from temporal import BACKGROUND, INSUFFICIENT, UNKNOWN
from windows import STEP_US, WIDTH


def _rate(n, d):
    return n / d if d else None


def _windows(frames):
    padded = frames + [None] * (-len(frames) % WIDTH)
    return [tuple(padded[i:i + WIDTH]) for i in range(0, len(padded), WIDTH)]


def _controls(frames, source):
    stationary, shuffled = temporal._controls(frames, 101, source)
    yield "stationary", _windows(stationary)
    yield "interrupted", _windows(frames[:(len(frames) + 1) // 2])
    yield "shuffled", _windows(shuffled)


class _Counts:
    def __init__(self):
        self.outputs = Counter()
        self.signers = set()
        self.hits = 0
        self.unavailable = 0
        self.shortest = self.longest = None

    def add(self, signer, slots, prediction, targets=()):
        self.outputs[prediction] += 1
        self.signers.add(signer)
        self.hits += prediction in targets
        if slots is None:
            self.unavailable += 1
            return
        if self.shortest is None or slots < self.shortest:
            self.shortest = slots
        if self.longest is None or slots > self.longest:
            self.longest = slots

    def grid(self):
        # Elapsed grid time from the first to the last slot. Internal gaps count.
        def span(slots):
            return (slots - 1) * STEP_US if slots else None
        return dict(step_us=STEP_US, min_slots=self.shortest, max_slots=self.longest,
                    min_span_us=span(self.shortest), max_span_us=span(self.longest))

    def summary(self):
        total = sum(self.outputs.values())
        insufficient, unknown = self.outputs[INSUFFICIENT], self.outputs[UNKNOWN]
        observable = total - insufficient
        predicted = observable - unknown
        return dict(total=total, signers=len(self.signers), grid=self.grid(),
                    predicted=predicted, coverage=_rate(predicted, total),
                    unrecognized=unknown, insufficient=insufficient,
                    abstentions=unknown + insufficient,
                    abstention_rate=_rate(unknown + insufficient, total),
                    unavailable=self.unavailable, observable=observable, observable_rate=_rate(observable, total))

    def positive(self):
        result = self.summary()
        total, observed = result["total"], result["observable"]
        result.update(correct=self.hits, wrong=result["predicted"] - self.hits,
                      accuracy=_rate(self.hits, total), misses=total - self.hits,
                      false_reject_rate=_rate(total - self.hits, total),
                      accuracy_given_intact_source=_rate(self.hits, total - self.unavailable),
                      accuracy_given_observable=_rate(self.hits, observed),
                      false_reject_rate_given_observable=_rate(observed - self.hits, observed),
                      accuracy_given_prediction=_rate(self.hits, result["predicted"]))
        return result

    def negative(self, labels, has_target):
        result = self.summary()
        total, observed, accepted = result["total"], result["observable"], result["predicted"]
        result.update(accepted=accepted, false_accept_rate=_rate(accepted, total),
                      false_accept_rate_given_observable=_rate(accepted, observed),
                      accepted_by_label={label: self.outputs[label] for label in labels})
        if has_target:
            result.update(target_accepted=self.hits,
                          target_false_accept_rate=_rate(self.hits, total),
                          target_false_accept_rate_given_observable=_rate(self.hits, observed))
        return result


def _challenge(counts, by_label, confusion, total):
    # Distinct directed pairs share the same source trials. Never sum their supports.
    result = counts.summary()
    eligible = result["total"]
    pairs = {}
    for label, targets in confusion.items():
        if not targets:
            continue
        row = by_label[label]
        summary = row.summary()
        support, observed = summary["total"], summary["observable"]
        pairs[label] = {}
        for target, tuning_count in targets.items():
            accepted = row.outputs[target]
            pairs[label][target] = dict(tuning_count=tuning_count, total=support,
                                        signers=summary["signers"], observable=observed,
                                        accepted=accepted, false_accept_rate=_rate(accepted, support),
                                        false_accept_rate_given_observable=_rate(accepted, observed))
    result.update(eligibility_rate=_rate(eligible, total), accepted=counts.hits,
                  false_accept_rate=_rate(counts.hits, eligible),
                  false_accept_rate_given_observable=_rate(counts.hits, result["observable"]),
                  classes_without_pairs=sorted(set(by_label) - set(pairs)), pairs=pairs)
    return result


def evaluate(checkpoint, records, confusion):
    """Consume (source label, signer, source hash, decoded windows) once per clip.

    Freeze the directed confusion counts from tuning before evaluation. An eligible
    clip contributes at most one challenge error. All primary rates include insufficient
    observations. Conditional rates exclude only those, unless a prediction is required.
    Empty denominators yield JSON null. Grid spans describe inputs, never runtime.
    """
    labels = list(checkpoint["labels"])
    columns = labels + [UNKNOWN, INSUFFICIENT]
    if (not labels or not all(isinstance(s, str) and s for s in labels)
            or len(set(columns)) != len(columns) or BACKGROUND in labels):
        raise ValueError("Invalid source vocabulary")
    if not isinstance(confusion, dict):
        raise ValueError("Invalid tuning confusion")
    for label, targets in confusion.items():
        if (label not in labels or not isinstance(targets, dict)
                or any(t not in labels or t == label or type(n) is not int or n <= 0
                       for t, n in targets.items())):
            raise ValueError("Invalid tuning confusion")

    def classify(sequence):
        prediction = temporal.predict(checkpoint, sequence)
        if prediction not in columns:
            raise ValueError("Unexpected classifier output")
        return prediction

    sources = set()
    originals, positive, challenge = _Counts(), _Counts(), _Counts()
    by_label = {label: _Counts() for label in labels}
    negatives = {k: _Counts() for k in (BACKGROUND, "stationary", "interrupted", "shuffled")}
    for label, signer, source, sequence in records:
        if (not all(isinstance(s, str) and s.strip() for s in (source, signer))
                or source in sources or (label != BACKGROUND and label not in by_label)):
            raise ValueError("Invalid or repeated evaluation record")
        sources.add(source)
        if sequence is None:
            if label == BACKGROUND or positive.unavailable:
                raise ValueError("Unexpected source failure")
            originals.add(signer, None, INSUFFICIENT)
            positive.add(signer, None, INSUFFICIENT)
            by_label[label].add(signer, None, INSUFFICIENT)
            if confusion.get(label):
                challenge.add(signer, None, INSUFFICIENT)
            continue
        frames = temporal._timeline(sequence)
        prediction = classify(sequence)
        originals.add(signer, len(frames), prediction)
        if label == BACKGROUND:
            negatives[BACKGROUND].add(signer, len(frames), prediction)
            continue
        positive.add(signer, len(frames), prediction, (label,))
        by_label[label].add(signer, len(frames), prediction, (label,))
        targets = confusion.get(label)
        if targets:
            challenge.add(signer, len(frames), prediction, targets)
        for key, control in _controls(frames, source):
            slots = len(temporal._timeline(control))
            negatives[key].add(signer, slots, classify(control), (label,))

    positives = positive.positive()
    per_class = {label: row.positive() for label, row in by_label.items()}
    for values in per_class.values():
        values["recall"] = values["accuracy"]
    controls = {k: row.negative(labels, k != BACKGROUND) for k, row in negatives.items()}
    for key, info in controls.items():
        info["unavailable"] = 0 if key == BACKGROUND else positive.unavailable
        info["planned"] = info["total"] + info["unavailable"]
    return dict(labels=labels, total=len(sources), signers=len(originals.signers), grid=originals.grid(),
                positive=positives, per_class=per_class,
                missing_classes=[s for s in labels if not by_label[s].signers],
                single_signer_classes=[s for s in labels if len(by_label[s].signers) == 1],
                confusion={s: {p: row.outputs[p] for p in columns} for s, row in by_label.items()},
                controls=controls,
                challenge=_challenge(challenge, by_label, confusion, positives["total"]))
