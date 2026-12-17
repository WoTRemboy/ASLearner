"""Regression tests for offline stream scoring. No media or learned parameters."""
import unittest
from types import SimpleNamespace
from unittest.mock import patch

import stream_study as study
from decision import Evidence, UNKNOWN
from stream import Event, Vote
from test_stream import A, movement


class ReplayTests(unittest.TestCase):
    def setUp(self):
        self.trial = study.Trial("a", 1, 40, 0, 40, 54)
        self.sources = [("a", movement(40)), ("b", movement(41))]

    def test_first_call_wins_even_when_corrected(self):
        good = Event(40, "settled", "a")
        for call, expected in ((good._replace(tick=30), "early"),
                               (Event(31, "settled", "b"), "wrong"), (good, "match")):
            events = [call, good]
            self.assertEqual(study.outcome(events, self.trial)[:2], (expected, 1))
            stats, clean = study.summarize([(events, [self.trial])], "settled")
            self.assertEqual(stats["extra"], 1)
            self.assertEqual(clean, [False])
        self.assertEqual(study.outcome([good], self.trial), ("match", 0, 0))
        self.assertEqual(study.outcome([good], self.trial, 1.)[0], "early")
        self.assertEqual(study.outcome([good._replace(tick=55)], self.trial), ("miss", 0, None))

    def test_pause_cut_and_following_window_boundaries(self):
        fixtures = dict(study.fixtures(self.sources, 0, 1))
        for gap in (8, 12, 16):
            frames, (window,) = fixtures["pause" + str(gap)]
            self.assertEqual((window.cut(.5), window.cut(.75), window.end), (28, 38 + gap, 48 + gap))
            self.assertEqual(window.stop, len(frames))
            self.assertEqual(frames[28:28 + gap], [frames[27]] * gap)
        for name in ("same4", "different14"):
            frames, (left, right) = fixtures[name]
            self.assertEqual(left.stop + 1, right.start)
            self.assertEqual(right.stop, len(frames))
            events = [Event(left.stop, "first", left.label), Event(right.stop, "first", right.label)]
            stats, clean = study.summarize([(events, [left, right])], "first")
            self.assertEqual(clean, [True])
            self.assertEqual((stats["first"], stats["second"]), (1, 1))
            events[0] = events[0]._replace(tick=right.start)
            stats, clean = study.summarize([(events, [left, right])], "first")
            self.assertEqual((stats["early"], stats["extra"], stats["miss"]), (1, 1, 1))
            self.assertEqual(clean, [False])

    def test_control_and_loss_have_distinct_success_conditions(self):
        for tick, silent in ((37, True), (38, False), (54, False)):
            group = [([Event(tick, "first", "a")], [self.trial])]
            stats, safe = study.summarize(group, "first", "lost")
            self.assertEqual(safe, [silent])
            self.assertEqual(stats["duringLoss"], int(not silent))
            stats, safe = study.summarize(group, "first", "late")
            self.assertEqual(stats, dict(any=1, events=1, trials=1))
            self.assertEqual(safe, [False])

    def test_different_pairing_preserves_both_marginals(self):
        src = [(label, []) for label in "aacabb"]
        mapping = study.partners(src)
        self.assertEqual(sorted(mapping.values()), list(range(len(src))))
        self.assertTrue(all(src[i][0] != src[j][0] for i, j in mapping.items()))
        with self.assertRaises(ValueError):
            study.partners(src[:3])

    def test_unsupported_terminal_or_identity_cannot_supply_a_vote(self):
        ref = dict(minimumTicks=21, threshold=.5)
        model = dict(detector={}, threshold=.55, resumeFloor=.45)
        evidence = Evidence("a", "a", .8, 21)
        for identity, score, expected in (("a", .8, A), ("a", .4, Vote("a", None)),
                                           ("a", None, Vote(None, None)), (UNKNOWN, .9, Vote(None, None))):
            current = evidence._replace(identity=identity, ending=score)
            with patch.object(study.prior, "evidence", return_value=(evidence, current, False)) as spy:
                vote = study.scorer(ref, model)
                self.assertEqual(vote((None,) * 20), Vote(None, None))
                spy.assert_not_called()
                self.assertEqual(vote((None,) * 21), expected)
                spy.assert_called_once()

    def test_synthetic_replay_is_repeatable_and_rejects_other_splits(self):
        rows = [(SimpleNamespace(label=k, part="tuning"), x)
                for k, x in self.sources + [(study.BACKGROUND, [None] * 20)]]
        result = study.compare(lambda _: A, rows)
        self.assertEqual(result, study.compare(lambda _: A, rows))
        self.assertEqual(result["trials"]["full"]["settled"]["clean"], 1)
        self.assertEqual(result["trials"]["same14"]["settled"]["clean"], 1)
        self.assertEqual(result["trials"]["same4"]["settled"]["clean"], 0)
        self.assertEqual(result["trials"]["lost"]["settled"]["duringLoss"], 0)
        self.assertFalse(any(result["backgroundEvents"].values()))
        rows[0][0].part = "train"
        with self.assertRaises(ValueError):
            study.compare(lambda _: A, rows)
