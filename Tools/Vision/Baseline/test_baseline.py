import json
import random
import unittest

from baseline import (INSUFFICIENT, LABELS, SEED, UNKNOWN, TemporalNet,
                      assignments, calibrate, digest, fit, run, trajectory, tuning_cases)
from windows import HANDS, POINTS, WIDTH, motion, validate_assignments, windows


class InputTests(unittest.TestCase):
    def setUp(self):
        self.row = assignments()[0]
        self.split = digest(assignments())

    def read(self, record):
        return windows(record, self.row, self.split)

    def fresh(self):
        return json.loads(json.dumps(trajectory(self.row, self.split)))

    def test_reject_unpinned_source_partition_or_schema(self):
        for key, replacement in (("schema", "other"), ("partition", "tuning"), ("partition", "test"),
                                 ("splitSHA", "a" * 64), ("sourceSHA", "f" * 64),
                                 ("provisional", 1), ("provisional", False)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.read({**self.fresh(), key: replacement})

    def test_reject_overlap_and_repeated_sources(self):
        for other in (self.row, self.row._replace(signer="extra"),
                      self.row._replace(source="a" * 64, part="tuning"),
                      self.row._replace(source="b" * 64, part="test")):
            with self.assertRaises(ValueError):
                validate_assignments([self.row, other])

    def test_incomplete_schema_and_short_window(self):
        record = self.fresh()
        del record["timeline"]["samples"][0]["signals"]["mask"]
        with self.assertRaises(ValueError):
            self.read(record)
        with self.assertRaises(ValueError):
            motion((None,))

    def test_nearest_tick_tie_padding_and_gap(self):
        record = self.fresh()
        timeline = record["timeline"]
        times = [0, 20_000, 35_000, 45_000, 64 * 40_000]
        timeline["samples"] = timeline["samples"][:len(times)]
        for sample, timestamp in zip(timeline["samples"], times):
            sample["timeUS"] = timestamp
        timeline["windows"] = [[0, 2] + [None] * 62, [4] + [None] * 63]
        first, second = self.read(record)
        self.assertIsNone(first[2])
        self.assertIsNotNone(second[0])
        self.assertEqual(first[1][0][0], timeline["samples"][2]["signals"]["points"][0]["x"])
        for bad in (1, 3, -1, True, 2.0):
            timeline["windows"][0][1] = bad
            with self.assertRaises(ValueError):
                self.read(record)

    def test_reject_invalid_time(self):
        for time in (0, -1, 42_000.0, 60_000_000):
            record = self.fresh()
            record["timeline"]["samples"][1]["timeUS"] = time
            with self.assertRaises(ValueError):
                self.read(record)

    def test_mask_and_coordinate_consistency(self):
        for mask, point in ((1, {"x": 0, "y": 0}), (True, None), (False, {"x": 0, "y": 0}),
                            (True, {"x": True, "y": 0}), (True, {"x": 0, "y": float("nan")}),
                            (True, {"x": 1.1, "y": 0})):
            record = self.fresh()
            signals = record["timeline"]["samples"][0]["signals"]
            signals["mask"][0], signals["points"][0] = mask, point
            with self.assertRaises(ValueError):
                self.read(record)

    def test_missing_not_origin_or_motion(self):
        record = self.fresh()
        samples = record["timeline"]["samples"]
        samples[0]["signals"]["points"][0] = {"x": 0, "y": 0}
        samples[1]["signals"]["points"][0] = None
        samples[1]["signals"]["mask"][0] = False
        window, = self.read(record)
        self.assertEqual(window[0][0], (0, 0))
        self.assertIsNone(window[1][0])
        self.assertTrue(all(j >= 3 for step in motion(window)[:2] for j, _ in step))


class BaselineTests(unittest.TestCase):
    def setUp(self):
        rows = assignments()
        self.training = [r for r in rows if r.part == "train"]
        self.tuning = [r for r in rows if r.part == "tuning"]
        self.split = digest(rows)

    def test_synthetic_split_guard(self):
        with self.assertRaises(ValueError):
            fit(self.training + self.tuning, self.split)
        with self.assertRaises(ValueError):
            fit(self.training, "f" * 64)
        with self.assertRaises(ValueError):
            tuning_cases(self.training, self.split)

    def test_do_not_reward_unobservable_controls(self):
        model = fit(self.training, self.split)
        target, positive, _, shuffled = tuning_cases(self.tuning, self.split)[0]
        with self.assertRaises(ValueError):
            calibrate(model, [(target, positive, (None,) * WIDTH, shuffled)])

    def test_weights_learn_and_tuning_is_read_only(self):
        model = fit(self.training, self.split)
        initial = TemporalNet(random.Random(SEED))
        self.assertNotEqual(initial.filters, model.filters)
        self.assertNotEqual(initial.head, model.head)
        prior = digest(vars(model))
        cases = tuning_cases(self.tuning, self.split)
        cutoff, result = calibrate(model, cases)
        self.assertEqual(prior, digest(vars(model)))
        self.assertGreater(cutoff, 0.5)
        self.assertEqual(result["positive"], 4)
        for target, positive, static, shuffled in cases:
            self.assertIn(target, LABELS)
            self.assertEqual(model.predict(positive, cutoff), target)
            self.assertEqual(model.predict(static, cutoff), UNKNOWN)
            self.assertEqual(model.predict(shuffled, cutoff), UNKNOWN)

    def test_no_interpolation_and_distinct_abstention(self):
        model = fit(self.training, self.split)
        _, moving, static, _ = tuning_cases(self.tuning, self.split)[0]
        self.assertEqual(model.predict(static, 0), UNKNOWN)
        body_only = (None,) * HANDS + ((0.2, 0.1),) * (POINTS - HANDS)
        for missing in (None, (None,) * POINTS, body_only):
            self.assertEqual(model.predict((missing,) * WIDTH, 0), INSUFFICIENT)
            broken = tuple(missing if i % 9 == 8 else p for i, p in enumerate(moving))
            self.assertEqual(model.predict(broken, 0), INSUFFICIENT)

    def test_reproducible_smoke_report(self):
        first, second = run(), run()
        self.assertEqual(first, second)
        self.assertEqual(first["dataset"], "synthetic-trajectory-v1")
        self.assertEqual(first["training"]["examples"], 8)
        self.assertNotIn("points", json.dumps(first))


if __name__ == "__main__":
    unittest.main()
