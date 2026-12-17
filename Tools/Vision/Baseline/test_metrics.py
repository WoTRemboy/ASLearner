"""Synthetic aggregate tests. No media, fitting, or file inputs."""
import json
import unittest
from unittest.mock import patch

import metrics
import temporal
from temporal import BACKGROUND, INSUFFICIENT, UNKNOWN
from windows import POINTS, STEP_US, WIDTH


def frame(index=1):
    return ((index / 500., .5),) + (None,) * (POINTS - 1)


def record(label="A", source="private-source", signer="private-signer", frames=None):
    if frames is None:
        frames = [frame()] * 12
    return label, signer, source, metrics._windows(frames)


class MetricsTests(unittest.TestCase):
    checkpoint = {"labels": ["A", "B", "C", "D"]}

    def test_one_vote_per_clip_and_nonexclusive_pair_support(self):
        rows = [record("A", "private-1"), record("A", "private-2"),
                record("A", "private-3", "second-signer"), record("B", "private-4"),
                record("C", "private-5"), record(BACKGROUND, "private-6", "third-signer"),
                record(BACKGROUND, "private-7"), record(BACKGROUND, "private-8")]
        # Original, stationary, interrupted, shuffled. No derived background clips.
        predictions = ["B", "B", "A", UNKNOWN,
                       "C", UNKNOWN, "B", INSUFFICIENT,
                       INSUFFICIENT, INSUFFICIENT, "C", UNKNOWN,
                       UNKNOWN, UNKNOWN, INSUFFICIENT, UNKNOWN,
                       "C", "C", UNKNOWN, UNKNOWN,
                       "C", INSUFFICIENT, UNKNOWN]
        pairs = {"A": {"B": 2, "C": 1}, "B": {"C": 1}, "D": {"A": 1}}
        with patch.object(temporal, "predict", side_effect=predictions) as predict:
            result = metrics.evaluate(self.checkpoint, iter(rows), pairs)
        self.assertEqual(predict.call_count, 23)
        self.assertEqual((result["total"], result["signers"]), (8, 3))
        self.assertEqual(result["missing_classes"], ["D"])
        self.assertEqual(result["single_signer_classes"], ["B", "C"])
        positive = result["positive"]
        self.assertEqual((positive["total"], positive["signers"]), (5, 2))
        self.assertEqual((positive["correct"], positive["wrong"], positive["misses"]), (1, 2, 4))
        self.assertEqual((positive["accuracy"], positive["false_reject_rate"]), (.2, .8))
        self.assertEqual((positive["coverage"], positive["abstention_rate"]), (.6, .4))
        self.assertEqual(positive["accuracy_given_prediction"], 1 / 3)
        self.assertEqual(positive["false_reject_rate_given_observable"], .75)
        self.assertEqual(result["per_class"]["A"]["signers"], 2)
        self.assertEqual(result["per_class"]["A"]["recall"], 0.)
        self.assertIsNone(result["per_class"]["D"]["recall"])
        self.assertEqual(result["confusion"]["A"],
                         {"A": 0, "B": 1, "C": 1, "D": 0, UNKNOWN: 0, INSUFFICIENT: 1})
        self.assertEqual(result["confusion"]["B"][UNKNOWN], 1)
        self.assertEqual(sum(sum(row.values()) for row in result["confusion"].values()), 5)

        challenge = result["challenge"]
        self.assertEqual((challenge["total"], challenge["accepted"]), (4, 2))
        self.assertEqual(challenge["eligibility_rate"], .8)
        self.assertEqual(challenge["classes_without_pairs"], ["C"])
        self.assertEqual(challenge["false_accept_rate"], .5)
        self.assertEqual(challenge["false_accept_rate_given_observable"], 2 / 3)
        for target in ("B", "C"):
            pair = challenge["pairs"]["A"][target]
            self.assertEqual((pair["total"], pair["accepted"], pair["observable"]), (3, 1, 2))
        self.assertIsNone(challenge["pairs"]["D"]["A"]["false_accept_rate"])

        controls = result["controls"]
        background = controls[BACKGROUND]
        self.assertEqual(background["false_accept_rate"], 1 / 3)
        self.assertEqual(background["false_accept_rate_given_observable"], .5)
        self.assertEqual(background["accepted_by_label"]["C"], 1)
        self.assertNotIn("target_accepted", background)
        for key, accepted, own in (("stationary", 2, 1), ("interrupted", 3, 1), ("shuffled", 0, 0)):
            control = controls[key]
            self.assertEqual((control["accepted"], control["target_accepted"]), (accepted, own))
            self.assertEqual(control["false_accept_rate"], accepted / 5)
            self.assertEqual(control["target_false_accept_rate_given_observable"], own / 4)
        payload = json.dumps(result, allow_nan=False)
        for _, signer, source, _ in rows:
            self.assertNotIn(signer, payload)
            self.assertNotIn(source, payload)

    def test_quarantine_is_a_miss_without_prediction_or_derived_inputs(self):
        broken = ("A", "signer", "broken", None)
        with patch.object(temporal, "predict", return_value="B") as spy:
            summary = metrics.evaluate(self.checkpoint, [broken, record("B")], {"A": {"C": 1}})
            self.assertEqual(spy.call_count, 4)
        self.assertEqual(summary["positive"]["accuracy"], .5)
        self.assertEqual(summary["positive"]["accuracy_given_intact_source"], 1)
        self.assertEqual(summary["confusion"]["A"][INSUFFICIENT], 1)
        self.assertIsNone(summary["per_class"]["A"]["grid"]["max_slots"])
        self.assertIsNone(summary["per_class"]["A"]["accuracy_given_observable"])
        self.assertEqual(summary["challenge"]["unavailable"], 1)
        self.assertEqual(summary["challenge"]["total"], 1)
        for key in ("stationary", "interrupted", "shuffled"):
            row = summary["controls"][key]
            self.assertEqual((row["planned"], row["unavailable"], row["total"]), (2, 1, 1))
        with self.assertRaises(ValueError):
            metrics.evaluate(self.checkpoint, [broken, ("B", "s", "other", None)], {})
        with self.assertRaises(ValueError):
            metrics.evaluate(self.checkpoint, [(BACKGROUND, "s", "bad", None)], {})

    def test_odd_prefix_across_windows_preserves_gaps_and_seed(self):
        frames = [frame(i) for i in range(129)]
        frames[1] = None
        frames[9] = (frame(9)[0], frame(10)[0]) + (None,) * (POINTS - 2)
        row = record(frames=frames)
        with patch.object(temporal, "predict", return_value=UNKNOWN) as predict:
            result = metrics.evaluate(self.checkpoint, [row], {})
        original, stationary, interrupted, shuffled = [c.args[1] for c in predict.call_args_list]
        self.assertIs(original, row[-1])
        self.assertEqual(temporal._timeline(stationary),
                         [frames[9] if f is not None else None for f in frames])
        self.assertEqual(temporal._timeline(interrupted), frames[:65])
        self.assertEqual(len(interrupted[1]), WIDTH)
        self.assertEqual(interrupted[1][1:], (None,) * 63)
        self.assertEqual(temporal._timeline(shuffled), temporal._controls(frames, 101, row[2])[1])
        self.assertEqual(result["grid"]["max_span_us"], 128 * STEP_US)
        self.assertEqual(result["controls"]["interrupted"]["grid"]["min_slots"], 65)
        self.assertIsNone(result["challenge"]["false_accept_rate"])

    def test_real_motion_gate_and_absent_populations(self):
        # No ranking occurs for stationary or insufficient evidence.
        cp = dict(self.checkpoint, prototypes={}, thresholds=dict(
            minimum_margin=0., maximum_roughness=.08, background_ratio=1.5))
        result = metrics.evaluate(cp, [record()], {})
        self.assertEqual(result["positive"]["unrecognized"], 1)
        self.assertEqual(result["positive"]["misses"], 1)
        self.assertIsNone(result["positive"]["accuracy_given_prediction"])
        interrupted = result["controls"]["interrupted"]
        self.assertEqual(interrupted["insufficient"], 1)
        self.assertEqual(interrupted["false_accept_rate"], 0.)
        self.assertIsNone(interrupted["false_accept_rate_given_observable"])
        self.assertIsNone(result["controls"][BACKGROUND]["false_accept_rate"])
        empty = metrics.evaluate(cp, [], {})
        self.assertIsNone(empty["positive"]["accuracy"])
        self.assertIsNone(empty["grid"]["max_span_us"])

    def test_reject_wrong_vocabulary_repeated_source_and_invalid_pair(self):
        with patch.object(temporal, "predict", return_value=UNKNOWN):
            for rows in ([record(), record(BACKGROUND)], [record("Z")], [record(signer=" ")]):
                with self.assertRaises(ValueError):
                    metrics.evaluate(self.checkpoint, rows, {})
            for bad in ({"A": {"A": 1}}, {"Z": {}}, {"A": {"Z": 1}}, {"A": {"B": True}},
                        {"A": {"B": 0}}, {"A": {UNKNOWN: 1}}):
                with self.assertRaises(ValueError):
                    metrics.evaluate(self.checkpoint, [], bad)
            for labels in ([], ["A", "A"], [BACKGROUND], [INSUFFICIENT]):
                with self.assertRaises(ValueError):
                    metrics.evaluate({"labels": labels}, [], {})
        with patch.object(temporal, "predict", return_value=BACKGROUND):
            with self.assertRaises(ValueError):
                metrics.evaluate(self.checkpoint, [record()], {})


if __name__ == "__main__":
    unittest.main()
