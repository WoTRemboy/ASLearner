"""Synthetic KAN-102 boundaries. No Slovo media, features or private weights."""

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import evaluate as e
from baseline import assignments, trajectory
from train import encode, digest
from windows import Assignment, validate_assignments, windows


class EvaluationTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.sign = assignments()[0]
        self.training = trajectory(self.sign, e.SPLIT)
        self.record = json.loads(encode(self.training))
        self.record["partition"] = "test"
        self.row = dict(sha256=self.sign.source, frames=len(self.record["timeline"]["samples"]),
                        partition="test", signer="fixture", label="123")

    def test_exact_quarantine_position_within_pinned_inputs(self):
        rows = [dict(frames=98, label="123") for _ in range(181)]
        valid, missing = e.eligible(rows)
        self.assertEqual(len(valid), 180)
        self.assertIs(missing, rows[11])
        for change in (dict(label="no_event"), dict(frames=53)):
            with self.assertRaises(ValueError):
                e.eligible(rows[:11] + [{**missing, **change}] + rows[12:])

    def test_grid_matches_development_without_admitting_test_to_training(self):
        self.assertEqual(e.decode(self.row, self.record), windows(self.training, self.sign, e.SPLIT))
        with self.assertRaises(ValueError):
            validate_assignments([Assignment(self.sign.source, "actor", "test", "123")])
        with self.assertRaises(ValueError):
            e.decode(self.row, self.training)

    def test_source_split_schema_and_masks(self):
        for key, value in (("partition", "tuning"), ("sourceSHA", "x"), ("splitSHA", "a"*64),
                           ("schema", "other"), ("provisional", 1)):
            with self.subTest(key=key), self.assertRaises(ValueError):
                e.decode(self.row, {**self.record, key: value})
        with self.assertRaises(ValueError):
            e.decode({**self.row, "frames": 2}, self.record)
        self.record["timeline"]["samples"][0]["signals"]["mask"][0] = False
        with self.assertRaises(ValueError):
            e.decode(self.row, self.record)

    def test_tick_ties_padding_gaps_and_invalid_indices(self):
        timeline = self.record["timeline"]
        timeline["samples"] = timeline["samples"][:5]
        self.row["frames"] = 5
        for s, t in zip(timeline["samples"], (0, 20000, 35000, 45000, 2560000)):
            s["timeUS"] = t
        timeline["windows"] = [[0, 2] + [None]*62, [4] + [None]*63]
        first, second = e.decode(self.row, self.record)
        self.assertIsNone(first[2])
        self.assertIsNotNone(second[0])
        for index in (True, 2.0, 3, 4):
            timeline["windows"][0][1] = index
            with self.assertRaises(ValueError):
                e.decode(self.row, self.record)

    def test_independent_model_and_challenge_pins(self):
        model = dict(labels=[str(i) for i in range(50)], thresholds={}, seed=101)
        payload = encode(model)
        self.root.joinpath("checkpoint.json").write_bytes(payload)
        with patch.object(e, "MODEL", digest(payload)), patch.object(e, "PAIRS", digest(encode({}))):
            experiment = dict(checkpoint_sha256=e.MODEL, labels=model["labels"], thresholds={}, confusion={})
            report = dict(checkpointSHA=e.MODEL, sourceSHA=e.CODE, cohortSHA=e.COHORT,
                          splitSHA=e.SPLIT, featureSHA=e.FEATURES, experiment=experiment)

            def save():
                self.root.joinpath("report.json").write_bytes(encode(report))
                self.root.joinpath("COMPLETE").write_text(digest(encode(report)))

            save()
            self.assertEqual(e.frozen(self.root), (model, {}))
            experiment["confusion"] = {"1": {"2": 1}}
            save()
            with self.assertRaises(ValueError):
                e.frozen(self.root)
            experiment["confusion"] = {}
            save()
            self.root.joinpath("checkpoint.json").write_bytes(b"{}")
            with self.assertRaises(ValueError):
                e.frozen(self.root)

    def test_early_stop_on_missing_or_changed_screen(self):
        self.root.joinpath("video").mkdir(mode=0o700)
        with self.assertRaises(ValueError):
            e.inputs(self.root, [])
        self.root.joinpath("overlap.json").write_bytes(b"{}")
        with self.assertRaises(ValueError):
            e.inputs(self.root, [])

    def test_existing_run_is_never_replaced(self):
        previous = self.root / "result"
        previous.mkdir()
        with patch.object(e, "frozen", return_value=({"labels": []}, {})), \
                patch.object(e, "inputs", return_value=[]), patch.object(e.metrics, "evaluate") as spy:
            with self.assertRaises(ValueError):
                e.run(self.root, self.root, Path(__file__).resolve())
            spy.assert_not_called()
        self.assertTrue(previous.is_dir())

    def test_confusion_output_includes_abstentions(self):
        counts = dict(labels=["123"], per_class={"123": dict(total=3, signers=2, recall=1/3,
                      coverage=1/3, misses=2, correct=1)}, confusion={"123": {"123": 1,
                      "insufficient": 1, "unrecognized": 1}})
        self.assertTrue(e.table(counts).endswith(b",2,1,1,1\n"))
        counts["confusion"]["123"]["insufficient"] = 0
        with self.assertRaises(ValueError):
            e.table(counts)


if __name__ == "__main__":
    unittest.main()
