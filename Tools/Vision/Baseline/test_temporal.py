"""Synthetic, in-memory contract tests only."""
import hashlib
import json
import unittest

from temporal import (BACKGROUND, INSUFFICIENT, UNKNOWN, _controls, _descriptor,
                      _timeline, predict, train)
from windows import Assignment, POINTS, WIDTH


def line(direction=1, *, x_offset=0., shift=0., scale=1., count=30):
    def xy(x, y):
        return (.5 + (x - .5) * scale + shift, .5 + (y - .5) * scale)
    frames = []
    for i in range(count):
        frame = [None] * POINTS
        x = .5 + x_offset + direction * (i - count / 2) * .01
        frame[0] = xy(x, .45)
        frame[5] = xy(x, .4)
        frame[8] = xy(x, .375)
        frame[44] = xy(.35, .55)
        frame[47] = xy(.65, .55)
        frames.append(tuple(frame))
    return [tuple(frames) + (None,) * (WIDTH - count)]


def data():
    result = []
    for category, actors in (("train", 2), ("tuning", 2)):
        for actor in range(actors):
            for label, direction in (("516", 1), ("901", -1), (BACKGROUND, 0)):
                alias = "synthetic-" + category + str(actor)
                sha = hashlib.sha256((alias + label).encode()).hexdigest()
                result.append((Assignment(sha, alias, category, label),
                               line(direction, x_offset=.01 * actor)))
    return result


class TemporalTests(unittest.TestCase):
    def test_order_selects_different_classes(self):
        cp, report = train(iter(data()))
        self.assertEqual(predict(cp, line(1)), "516")
        self.assertEqual(predict(cp, line(-1)), "901")
        self.assertEqual(report["tuning"]["positive"]["correct"], 4)
        for control in ("stationary", "shuffled", BACKGROUND):
            self.assertEqual(report["tuning"][control]["accepted"], 0)

    def test_shoulders_are_position_and_scale_reference(self):
        initial = _descriptor(_timeline(line()))[0]
        translated = _descriptor(_timeline(line(scale=.7, shift=.1)))[0]
        self.assertEqual(len(initial), len(translated))
        for a, b in zip(initial, translated):
            self.assertAlmostEqual(a, b)

    def test_handshape_is_retained(self):
        frames = _timeline(line())
        changed = [tuple((p[0], p[1] + .02) if j == 8 else p for j, p in enumerate(f))
                   for f in frames]
        self.assertNotEqual(_descriptor(frames), _descriptor(changed))

    def test_padding_interruption_and_missing_hands(self):
        cp, _ = train(iter(data()))
        self.assertEqual(predict(cp, line(0)), UNKNOWN)
        self.assertEqual(predict(cp, line(count=8)), INSUFFICIENT)
        self.assertEqual(predict(cp, [(None,) * WIDTH]), INSUFFICIENT)
        sparse = tuple(None if i % 8 == 7 else f for i, f in enumerate(line()[0]))
        self.assertEqual(predict(cp, [sparse]), INSUFFICIENT)
        invisible = tuple([None] * POINTS)
        self.assertEqual(predict(cp, [(invisible,) * WIDTH]), INSUFFICIENT)
        with self.assertRaises(ValueError):
            predict(cp, [(invisible,) * 63])

    def test_jump_between_static_segments_is_not_observed_motion(self):
        cp, _ = train(iter(data()))
        f = line()[0]
        for gap in (None, (None,) * POINTS):
            sequence = [(f[0],) * 15 + (gap,) + (f[29],) * 14 + (None,) * 34]
            self.assertEqual(predict(cp, sequence), UNKNOWN)

    def test_gaps_survive_control_generation(self):
        frames = _timeline(line())
        frames[7] = None
        for control in _controls(frames, 101, "seed"):
            self.assertEqual([f is None for f in control], [f is None for f in frames])

    def test_signer_balance_and_tuning_isolation(self):
        cases = data()
        cp, _ = train(iter(cases))
        duplicate = (cases[0][0]._replace(source="f" * 64), cases[0][1])
        augmented, _ = train(iter(cases + [duplicate]))
        self.assertEqual(cp["prototypes"], augmented["prototypes"])
        cases[-2] = (cases[-2][0], line(1))
        changed, _ = train(iter(cases))
        self.assertEqual(cp["prototypes"], changed["prototypes"])

    def test_duplicate_and_cross_partition_rejected(self):
        for mutation in (dict(part="test"), dict(signer=data()[-1][0].signer),
                         dict(source=data()[-1][0].source), dict(label=UNKNOWN)):
            cases = data()
            cases[0] = (cases[0][0]._replace(**mutation), cases[0][1])
            with self.assertRaises(ValueError):
                train(iter(cases))

    def test_no_background_or_unobservable_controls(self):
        cases = data()
        with self.assertRaises(ValueError):
            train((row, seq) for row, seq in cases if row.label != BACKGROUND)
        with self.assertRaises(ValueError):
            train((row, [(None,) * WIDTH] if row.label == BACKGROUND else seq)
                  for row, seq in cases)

    def test_counts_for_missing_and_sparse_classes(self):
        cases = data()
        cases[-2] = (cases[-2][0]._replace(label="960"), cases[-2][1])
        cases[-3] = (cases[-3][0], line(count=4))
        cp, report = train(iter(cases))
        self.assertNotIn("960", cp["labels"])
        self.assertIn("960", report["unsupported"])
        self.assertEqual(report["per_class"]["516"]["tuning"]["insufficient"], 1)
        self.assertEqual(report["per_class"]["901"]["usable_train_signers"], 2)

    def test_background_remains_a_rejection_reference_only(self):
        cases = data()
        cp, _ = train(iter(cases))
        self.assertNotIn(BACKGROUND, cp["labels"])
        self.assertIn(BACKGROUND, cp["prototypes"])
        self.assertEqual(len(cp["prototypes"][BACKGROUND]["styles"]), 2)
        with self.assertRaises(ValueError):
            train((a, b) for a, b in cases if a.part != "train" or a.label != BACKGROUND)

    def test_repeatable_aggregate_no_source_or_signer_in_output(self):
        cp, report = train(iter(data()))
        self.assertEqual(train(iter(data())), (cp, report))
        serialized = json.dumps((cp, report), allow_nan=False)
        for row, _ in data():
            self.assertNotIn(row.signer, serialized)
            self.assertNotIn(row.source, serialized)
        digest = hashlib.sha256(json.dumps(cp, sort_keys=True, separators=(",", ":"),
                                           allow_nan=False).encode()).hexdigest()
        self.assertEqual(digest, report["checkpoint_sha256"])
        self.assertEqual(predict(json.loads(json.dumps(cp)), line()), "516")


if __name__ == "__main__":
    unittest.main()
