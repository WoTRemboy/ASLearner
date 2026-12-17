"""Synthetic comparisons of the deploy-independent decision stages."""
import json
import subprocess
import sys
import unittest
from unittest.mock import patch

import numpy as np

import decision
import experiment
from decision import Evidence, INCOMPLETE, INSUFFICIENT, UNKNOWN, array, decide, predict
from temporal import _timeline, train
from test_temporal import data, line


class MotionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        pairs = data()
        baseline, _ = train(pairs)
        training = [(a.label, a.signer, array(_timeline(seq))) for a, seq in pairs if a.part == "train"]
        cls.model = experiment.fit(training, baseline)
        cls.model.update(threshold=.5, minimumTicks=1)
        cls.pairs = pairs

    def test_cli_does_not_echo_unexpected_private_paths(self):
        extra = "/synthetic/private-signer"
        result = subprocess.run([sys.executable, "-B", experiment.__file__, "a", "b", "c", "d", extra],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertNotIn(extra, result.stderr + result.stdout)
        self.assertIn("Expected a manifest", result.stderr)

    def test_json_and_repeated_attempts(self):
        checkpoint = json.loads(json.dumps(self.model, allow_nan=False))
        self.assertNotIn("synthetic-", json.dumps(checkpoint))
        self.assertEqual(predict(checkpoint, line()), "516")
        self.assertEqual(predict(checkpoint, line(-1)), "901")
        self.assertEqual(predict(checkpoint, line(count=8)), INSUFFICIENT)
        self.assertEqual(predict(checkpoint, line(0)), UNKNOWN)
        self.assertEqual(predict(checkpoint, line()), "516")

    def test_ties_terminal_dropout_and_controlled_threshold(self):
        with patch("decision.recognition.score", return_value={"516": .7, "901": .7}):
            self.assertEqual(predict(self.model, line()), UNKNOWN)
        with patch("decision.completion.score", return_value=.49):
            self.assertEqual(predict(self.model, line()), INCOMPLETE)
        lost = list(line()[0])
        lost[29] = (None,) * 59
        self.assertEqual(predict(self.model, [lost]), INSUFFICIENT)
        for value in (None, float("nan"), float("inf")):
            self.assertEqual(decide(Evidence("516", "901", value, 20), .5), INSUFFICIENT)
        self.assertEqual(decide(Evidence("516", "901", .5, 20), .5), "901")

    def test_cross_window_prefix_is_independent_of_suffix(self):
        a = _timeline(line(count=33)) + _timeline(line(count=32))
        b = a[:33] + _timeline(line(-1, count=32))
        a[6] = b[6] = None
        v, w = (dict(experiment.variants(seq, "test")) for seq in (a, b))
        self.assertEqual([len(v[k]) for k in ("quarter", "half", "threeQuarter")], [17, 33, 49])
        for key in ("half", "heldHalf"):
            self.assertEqual(v[key], w[key])
            self.assertTrue(np.isnan(array(v[key])[6]).all())
        self.assertEqual(v["heldHalf"][33:], [a[32]] * 32)
        self.assertEqual(_timeline([a[:64], a[64:] + [None] * 63]), a)

    def test_cut_ending_in_grid_gap_matches_both_window_predictors(self):
        from metrics import _windows
        import temporal
        for n, missing, name in ((56, 41, "threeQuarter"), (55, 27, "half")):
            frames = _timeline(line(count=n))
            frames[missing] = None
            cases = dict(experiment.variants(frames, "test"))
            clip = cases[name]
            self.assertEqual(len(clip), missing)
            evidence = decision.inspect(self.model["baseline"], self.model["classifier"],
                                        self.model["detector"], clip)
            windows = _windows(frames[:missing + 1])
            self.assertEqual(evidence.baseline, temporal.predict(self.model["baseline"], windows))
            self.assertEqual(decide(evidence, .5), predict(self.model, windows))
            frames[missing] = (None,) * 59
            self.assertEqual(len(dict(experiment.variants(frames, "test"))[name]), missing + 1)

    def test_train_and_test_cannot_be_scored_as_tuning(self):
        a, seq = self.pairs[0]
        for part in ("test", "train"):
            with self.assertRaises(ValueError):
                experiment.score_cases(self.model, [(a._replace(part=part), seq)])

    def test_compare_does_not_change_identity_or_use_an_all_reject_rule(self):
        rows = experiment.score_cases(self.model, [(a, s) for a, s in self.pairs if a.part == "tuning"])
        model = dict(self.model)
        result = experiment.compare(model, rows)
        self.assertEqual(result, experiment.compare(model, rows))
        self.assertEqual(result["tuning"]["identity"]["positive"]["target"], 4)
        self.assertEqual(result["tuning"]["combined"]["positive"]["target"], 4)
        self.assertEqual(result["tuning"]["combined"]["stationary"]["accepted"], 0)
        self.assertEqual(set(result["perClass"]), {"516", "901"})
        with self.assertRaises(ValueError):
            experiment.select(rows, decide, [2.])
        for broken in ([], [("516", Evidence(INSUFFICIENT, INSUFFICIENT, None, 0))]):
            with self.assertRaises(ValueError):
                experiment.select(dict(rows, half=broken), decide, [.5])

    def test_joint_rule_requires_both_duration_and_terminal_evidence(self):
        full = Evidence("516", "516", .9, 24)
        self.assertEqual(decide(full, .5, 24), "516")
        self.assertEqual(decide(full._replace(slots=23), .5, 24), INCOMPLETE)
        self.assertEqual(decide(full._replace(ending=.49), .5, 24), INCOMPLETE)
        self.assertEqual(decide(full._replace(ending=None), .5, 24), INSUFFICIENT)
        self.assertEqual(decide(full._replace(identity=UNKNOWN), .5, 24), UNKNOWN)

    def test_duration_matched_scores(self):
        full = Evidence("516", "516", .75, 24)
        cuts = [("516", full._replace(ending=v)) for v in (.25, .75, None)]
        rows = dict(positive=[("516", full)], half=cuts, threeQuarter=[("516", full._replace(slots=25))])
        matched = experiment.equal_duration(rows)
        self.assertEqual(matched["half"], dict(pairs=2, higher=1, tied=1))
        self.assertEqual(matched["threeQuarter"]["pairs"], 0)

    def test_mathematically_tied_losses_prefer_more_correct(self):
        def attempts(high, low, wrong=0):
            scores = [("516", .8)] * high + [("516", .6)] * low + [("901", .6)] * wrong
            scores += [("516", .1)] * (128 - len(scores))
            return [("516", Evidence("516", label, score, 30)) for label, score in scores]

        rows = dict(positive=attempts(100, 1, 2), half=attempts(15, 1),
                    shuffled=attempts(1, 1), stationary=attempts(0, 0), no_event=attempts(0, 0))
        self.assertEqual(experiment.select(rows, decide, [.5, .75]), .5)

    def test_variant_counts_and_threshold_tie_break(self):
        full = Evidence("516", "516", .75, 35)
        early = Evidence("516", "516", .25, 18)
        wrong = Evidence("516", "901", .5, 30)
        unknown = Evidence(UNKNOWN, UNKNOWN, None, 22)
        rows = dict(positive=[("516", full), ("516", wrong)], half=[("516", early)],
                    stationary=[("516", unknown)], shuffled=[("516", unknown)],
                    no_event=[("no_event", unknown)])
        self.assertEqual(experiment.select(rows, decide, [.25, .5, .7, .75]), .75)
        metrics = experiment.report(rows, lambda e: decide(e, .75))
        self.assertEqual(metrics["positive"]["incomplete"], 1)
        self.assertEqual(metrics["half"]["accepted"], 0)
        self.assertEqual(metrics["no_event"]["unrecognized"], 1)
        self.assertEqual(experiment.loss(metrics), .5)
