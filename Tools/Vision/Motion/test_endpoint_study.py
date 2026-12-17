"""Synthetic regression checks for a paired endpoint study."""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import endpoint
import endpoint_study as study
import experiment
import temporal
from decision import Evidence, INCOMPLETE, INSUFFICIENT, UNKNOWN, array, decide
from metrics import _windows
from test_temporal import data, line
from train import digest, encode


class EndpointStudyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        pairs = data()
        baseline, _ = temporal.train(pairs)
        train = [(row.label, row.signer, array(temporal._timeline(seq)))
                 for row, seq in pairs if row.part == "train"]
        cls.reference = experiment.fit(train, baseline)
        cls.reference.update(threshold=.43, minimumTicks=21)
        cls.candidate = dict(referenceSHA=study.REFERENCE, detector=endpoint.fit(train), threshold=.5, resumeFloor=.45)
        cls.tuning = [(row, temporal._timeline(seq)) for row, seq in pairs if row.part == "tuning"]

    def test_prediction_and_json_replay(self):
        reference, model = json.loads(json.dumps([self.reference, self.candidate], allow_nan=False))
        old, new = study.score(reference, model["detector"], self.tuning)
        for name, group in old.items():
            for (label, a), (other, b) in zip(group, new[name]):
                self.assertEqual(label, other)
                self.assertEqual(a._replace(ending=b.ending), b)
        for row, frames in self.tuning:
            if row.label == "no_event":
                continue
            for _, clip in study.probes(frames):
                a, b, restart = study.evidence(reference, model["detector"], clip)
                minimum = .45 if restart and decide(a, .43, 21) == b.identity else .5
                self.assertEqual(study.predict(reference, model, _windows(clip)), decide(b, minimum, 21))
        self.assertEqual(study.predict(reference, model, line(0)), UNKNOWN)
        self.assertEqual(study.predict(reference, model, line(count=7)), INSUFFICIENT)
        with self.assertRaises(ValueError):
            study.predict(reference, dict(model, referenceSHA="other"), line())

    def test_unchanged_identity_and_endpoint_support(self):
        frames = temporal._timeline(line(count=40))
        detector = self.candidate["detector"]
        with patch("endpoint.score", return_value=.9):
            a, b = study.observe(self.reference, detector, frames)
            self.assertEqual(decide(b, .5, 21), a.identity)
            self.assertEqual(decide(b._replace(slots=20), .5, 21), INCOMPLETE)
            self.assertEqual(decide(b._replace(slots=21), .5, 21), "516")
        with patch("endpoint.score", return_value=None):
            with self.assertRaises(ValueError):
                study.observe(self.reference, detector, frames)
        frames[-1] = (None,) * 59
        self.assertEqual(study.predict(self.reference, self.candidate, _windows(frames)), INSUFFICIENT)

    def test_paused_prefix_never_sees_resumed_frames(self):
        frames = temporal._timeline(line(count=60)) + temporal._timeline(line(count=5))
        frames[12] = None
        other = frames[:33] + temporal._timeline(line(-1, count=32))
        a, b = (dict(study.probes(seq)) for seq in (frames, other))
        self.assertEqual(len(a["sevenEighths"]), 57)
        self.assertEqual(len(a["resumed"]), 73)
        self.assertEqual(a["resumed"][:33] + a["resumed"][41:], frames)
        for tick in range(1, 9):
            key = "pause" + str(tick)
            self.assertEqual(a[key], b[key])
            self.assertEqual(a[key], frames[:33] + [frames[32]] * tick)
        self.assertNotEqual(a["resumed"], b["resumed"])
        frames[32] = None
        paused = dict(study.probes(frames))["pause1"]
        self.assertIsNone(paused[-2])
        self.assertEqual(paused[-1], (None,) * 59)

    def test_calibration_does_not_use_late_or_resumed_diagnostics(self):
        old, rows = study.score(self.reference, self.candidate["detector"], self.tuning)
        before = study.select(rows, 21)
        extras = study.score(self.reference, self.candidate["detector"], self.tuning, diagnostics=True)
        self.assertFalse(rows.keys() & extras[1].keys())
        self.assertEqual(before, study.select({**rows, **extras[1]}, 21))
        row, seq = self.tuning[0]
        with self.assertRaises(ValueError):
            study.score(self.reference, self.candidate["detector"], [(row._replace(part="test"), seq)])

    def test_count_one_early_event_per_source_and_paired_recovery(self):
        def probe(score):
            return ("516", Evidence("516", "516", score, 35))
        rows = {k: [probe(.1), probe(.1)] for k in ("half", "threeQuarter", "sevenEighths", "heldHalf", "pausedCut")}
        rows.update(positive=[probe(.9), probe(.3)], resumed=[probe(.9), probe(.9)])
        for tick in range(1, 9):
            rows["pause" + str(tick)] = [probe(.1), probe(.9)]
        def policy(e):
            return decide(e, .5, 21)
        result = study.summarize(rows, policy, [True, False])
        self.assertEqual(result["pause"], dict(total=2, premature=1, clearThenMatch=1))
        self.assertEqual(result["observablePause"], dict(total=1, premature=0, clearThenMatch=1))
        self.assertEqual(result["fullToResumed"], dict(gained=1, lost=0))
        changes = study.paired(rows, rows, policy, lambda e: decide(e, .25, 21))
        self.assertEqual(changes["positive"], dict(gained=1, lost=0))

    def test_restart_scan_counts_each_source_once_and_excludes_future_ticks(self):
        row = next(row for row, _ in self.tuning if row.label != "no_event")
        frames = temporal._timeline(line(count=40))
        frames[22] = None
        hit = Evidence("516", "516", .9, 30)
        miss = hit._replace(ending=.1)
        with patch("endpoint_study.evidence", return_value=(hit, miss, False)) as seen:
            result = study.scan_restart(None, None, [(row, frames)], lambda e: decide(e, .5),
                                        lambda e: decide(e, .5), lambda pair: decide(pair[1], .5))
        self.assertEqual(result, dict(total=1, observations=9, original=1, plain=0,
                                      candidate=0, stable=0, changes=dict(gained=0, lost=1),
                                      stableEnds={k: dict(target=0, wrong=0) for k in ("positive", "resumed")}))
        self.assertEqual(seen.call_args_list[0].args[2], frames[:20] + [frames[19]] * 8 + frames[20:21])
        self.assertEqual(seen.call_args_list[8].args[2], frames[:20] + [frames[19]] * 8 + frames[20:30])
        with self.assertRaises(ValueError):
            study.scan_restart(None, None, [(row._replace(part="test"), frames)], None, None, None)

    def test_stability_needs_three_adjacent_identical_ids(self):
        for gap in (None, INCOMPLETE, UNKNOWN, INSUFFICIENT, "901"):
            self.assertIsNone(study.stable(["516", gap, "516"]))
        self.assertIsNone(study.stable([UNKNOWN] * 3))
        self.assertIsNone(study.stable(["516"] * 2))
        self.assertEqual(study.stable(["901"] + ["516"] * 3), "516")

    def test_wrong_early_calls_and_swapped_sources_do_not_cancel(self):
        def pair(guess):
            return "516", Evidence(guess, guess, .9, 32)

        names = ["half", "threeQuarter", "sevenEighths", "heldHalf", "pausedCut"]
        names += ["pause" + str(i) for i in range(1, 9)]
        before = {key: [pair(INSUFFICIENT)] * 2 for key in names}
        before.update(positive=[pair("516")] * 2, resumed=[pair("516")] * 2)
        after = dict(before)
        before["half"] = [pair("901"), pair(INSUFFICIENT)]
        after["pause8"] = [pair(INSUFFICIENT), pair("901")]

        def policy(e):
            return decide(e, .5, 21)

        delta = study.paired(before, after, policy, policy)
        self.assertEqual(delta["premature"], dict(gained=1, lost=1))
        self.assertEqual(delta["clearThenMatch"], dict(gained=1, lost=1))
        self.assertEqual(study.summarize(before, policy, [False, False])["observablePause"],
                         dict(total=0, premature=0, clearThenMatch=0))
        with self.assertRaises(ValueError):
            study.events(dict(before, pause1=[]), policy)

    def test_visible_resumption_and_gaps(self):
        frames = temporal._timeline(line(count=41))
        self.assertTrue(study.observable(frames))
        for middle in (None, (None,) * 59):
            self.assertFalse(study.observable(frames[:20] + [middle] + frames[21:]))
        self.assertFalse(study.observable(frames[:20] + [frames[20]] * 21))
        self.assertFalse(study.observable(frames[:21] + [None] + [frames[-1]] * 19))
        self.assertFalse(study.observable(frames[:-1] + [(None,) * 59]))
        frames[35] = None
        self.assertEqual(len(dict(study.probes(frames))["sevenEighths"]), 35)
        a = dict(study.probes(frames))["pausedCut"]
        b = dict(study.probes(frames[:31] + [None] * 10))["pausedCut"]
        self.assertEqual(a, b)
        self.assertEqual(a, frames[:14] + [frames[13]] * 6 + frames[14:31])

    def test_resumption_only_relaxes_a_supported_borderline_score(self):
        old = Evidence("516", "516", .43, 21)
        new = old._replace(ending=.45)

        def result(a=old, b=new, restarted=True):
            return study.guarded((a, b, restarted), .55, .45, .43, 21)

        self.assertEqual(result(), "516")
        self.assertEqual(result(restarted=False), INCOMPLETE)
        self.assertEqual(result(a=old._replace(ending=.42)), INCOMPLETE)
        self.assertEqual(result(b=new._replace(ending=.449)), INCOMPLETE)
        self.assertEqual(result(b=new._replace(ending=None)), INSUFFICIENT)
        self.assertEqual(result(b=new._replace(slots=20)), INCOMPLETE)
        self.assertEqual(result(b=new._replace(identity=UNKNOWN)), UNKNOWN)
        self.assertEqual(result(b=new._replace(ending=.55), restarted=False), "516")

    def test_selection_requires_full_support_and_prefers_a_feasible_threshold(self):
        def evidence(level, answer="516"):
            return ("516", Evidence("516", answer, level, 32))
        full = [evidence(.93)] * 67 + [evidence(.42)] * 10
        rows = {k: [evidence(.02)] for k in ("quarter", "half", "heldHalf", "no_event",
                                           "shuffled", "stationary")}
        rows.update(positive=full, threeQuarter=[evidence(.44)] * 32 + [evidence(.02)] * 96)
        # The unconstrained objective favours lower thresholds here.
        self.assertEqual(study.select(rows, 21), .90)
        with self.assertRaises(ValueError):
            study.select(dict(rows, stationary=[]), 21)
        with self.assertRaises(ValueError):
            study.select(dict(rows, positive=[evidence(.02)]), 21)
        # With too few matches the experiment still reports the trade-off.
        rows.update(positive=full[:12])
        threshold = study.select(rows, 21)
        metrics = experiment.report(rows, lambda e: decide(e, threshold, 21))
        self.assertFalse(study.within_limits(metrics))

    def test_paused_training_pairs_never_share_future_observations(self):
        seq = array(temporal._timeline(line(count=40)))
        with patch("endpoint._features", side_effect=lambda x: x):
            full, cut = endpoint._paused_pair(seq)
            self.assertEqual(len(full), 46)
            self.assertEqual(len(cut), 36)
            self.assertEqual(full[:14].tobytes(), seq[:14].tobytes())
            self.assertEqual(full[20:].tobytes(), seq[14:].tobytes())
            seq[30:] = 0.
            self.assertEqual(endpoint._paused_pair(seq)[1].tobytes(), cut.tobytes())
            seq[14:30] = seq[13]
            self.assertIsNone(endpoint._paused_pair(seq))
            seq[13] = float("nan")
            self.assertIsNone(endpoint._paused_pair(seq))

    def test_augmentation_preserves_class_weight(self):
        training = [("516", "private", array(temporal._timeline(line(count=40))))]
        with patch("endpoint._boost", return_value=[]) as boost:
            endpoint.fit(training, augment=True)
            _, target, weights = boost.call_args.args
            self.assertEqual(weights[-2:].tolist(), [.25, .25])
            self.assertAlmostEqual(weights[target == 1.].sum(), 1.)
            self.assertAlmostEqual(weights[target == 0.].sum(), 1.)

    def test_stale_frozen_checkpoint_or_report(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp).resolve()
            payload = encode(self.reference)
            (folder / "checkpoint.json").write_bytes(payload)
            with self.assertRaises(ValueError):
                study.frozen(folder)
            (folder / "report.json").write_bytes(b"{}")
            (folder / "COMPLETE").write_bytes(b"0" * 64)
            with patch.object(study, "REFERENCE", digest(payload)), self.assertRaises(ValueError):
                study.frozen(folder)
