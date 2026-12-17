"""Synthetic 25 Hz streams. The vote callback replaces the private models."""
import unittest

from stream import Event, LIMIT, SETTLE, Stream, Vote, settled, speeds


A = Vote("a", "a")
B = Vote("b", "b")
WEAK = Vote("a", None)


def pose(x, other=None):
    frame = [None] * 59
    frame[44], frame[47] = [.3, .5], [.7, .5]
    for offset, value in ((0, x), (21, other)):
        if value is not None:
            for i in range(6):
                frame[offset + i] = [value, .3]
    return frame


def movement(n=24, other=None):
    return [pose(.4 if i % 2 == 0 else .42, other) for i in range(n)]


def feed(detector, frames):
    return [e for frame in frames for e in detector.push(frame)]


def endings(events):
    return [e.tick for e in events if e.policy == "settled"]


class StreamTests(unittest.TestCase):
    def setUp(self):
        self.detector = Stream(lambda _: A)

    def test_quiet_requires_observed_transitions_and_never_flushes(self):
        src = movement()
        events = feed(self.detector, src + [src[-1]] * (SETTLE - 1))
        self.assertEqual(events, [Event(3, "first", "a"), Event(5, "stable", "a")])
        self.assertEqual(self.detector.push(src[-1]),
                         (Event(24 + SETTLE, "settled", "a"), Event(24 + SETTLE, "strict", "a")))
        self.assertEqual(feed(self.detector, [src[-1]] * 500), [])

    def test_only_same_side_motion_can_start(self):
        frames = [pose(.4, .4), pose(.42, .4), pose(.42, .42)]
        self.assertFalse(feed(self.detector, frames + [frames[-1]] * SETTLE))
        sparse = pose(.5)
        sparse[:3] = [None] * 3
        self.assertEqual(speeds(sparse, sparse, .4), (None, None))
        self.assertFalse(feed(self.detector, [sparse, None, pose(.42)] * 30))

    def test_resumption_cancels_the_old_decision(self):
        src = movement()
        pause = [src[-1]] * (SETTLE - 1)
        resumed = src + pause + src
        calls = feed(self.detector, resumed + [src[-1]] * (SETTLE + 2))
        self.assertEqual(endings(calls), [len(resumed) + SETTLE])
        self.assertEqual(len(calls), 4)
        self.detector.cancel()
        calls = feed(self.detector, (src + [src[-1]] * SETTLE) * 2)
        self.assertEqual(endings(calls), [24 + SETTLE, 2 * (24 + SETTLE)])
        self.assertEqual(len(calls), 8)

    def test_gap_or_pause_requires_real_movement_before_scoring_again(self):
        src = movement(other=.7)
        for lost in ([None], [None] * 2, [None] * 3, [pose(None, .7)] * 20, [src[-1]] * 7):
            self.detector.cancel()
            feed(self.detector, src)
            drift = [pose(x, .7) for x in (.42, .4248, .4296)]
            self.assertFalse(feed(self.detector, lost + drift + [drift[-1]] * SETTLE))
            self.assertEqual(len(endings(feed(self.detector, src + [src[-1]] * SETTLE))), 1)

    def test_gap_preserves_one_empty_tick_and_resets_at_three_missing_transitions(self):
        src = movement()
        for gap in (1, 2, 3):
            prefixes = []
            detector = Stream(lambda x: prefixes.append(x) or A)
            calls = feed(detector, src + [None] * gap + src + [src[-1]] * SETTLE)
            self.assertEqual(len(endings(calls)), 1)
            if gap == 1:
                self.assertEqual(len(prefixes[-1]), 49)
                self.assertIsNone(prefixes[-1][24])
            else:
                self.assertLessEqual(len(prefixes[-1]), 25)

    def test_evidence_cannot_cross_pauses_or_override_disagreement(self):
        self.assertEqual(settled([A, WEAK]), "a")
        self.assertIsNone(settled([A, WEAK], strict=True))
        for votes in ([], [A], [A, B, A], [A, A, Vote(None, None)], [A, A, Vote("b", None)]):
            self.assertIsNone(settled(votes))
        src = movement(4)
        events = feed(self.detector, src + [src[-1]] * 2 + src[:2] + [src[1]] * SETTLE)
        self.assertEqual(events, [Event(3, "first", "a")])

    def test_quiet_does_not_consume_prefix_budget_and_overrun_does_not_rearm(self):
        for n in (63, 64, 65, 84, LIMIT, LIMIT + 1, LIMIT * 4):
            self.detector.cancel()
            src = movement(n)
            calls = feed(self.detector, src + [src[-1]] * SETTLE)
            self.assertEqual(endings(calls), [n + SETTLE] if n <= LIMIT else [])
            self.assertEqual(sum(e.policy == "first" for e in calls), 1)
            self.assertLessEqual(len(self.detector.history), 6)

    def test_retention_only_extends_unconfirmed_pauses(self):
        src = movement()
        for pause in (16, 20):
            detector = Stream(lambda x: A if len(x) > 42 else WEAK, retain_ticks=7)
            frames = src + [src[-1]] * pause + src + [src[-1]] * SETTLE
            self.assertEqual(endings(feed(detector, frames)), [len(frames)] if pause < 20 else [])
        detector = Stream(lambda _: A, retain_ticks=7)
        self.assertEqual(endings(feed(detector, src + [src[-1]] * SETTLE)), [24 + SETTLE])

    def test_snapshot_causality_and_cancel(self):
        prefixes = []
        detector = Stream(lambda p: prefixes.append(p) or A)
        src = movement()
        before = feed(detector, src)
        self.assertEqual(before, feed(self.detector, src))
        self.assertEqual([len(p) for p in prefixes], list(range(3, 25)))
        src[0][0][0] = .99
        self.assertEqual(prefixes[-1][0][0], (.4, .3))
        detector.cancel()
        self.assertFalse(feed(detector, [src[-1]] * 100))
        self.assertEqual(detector.tick, 100)

    def test_callback_cancellation_and_failure_invalidate_old_votes(self):
        for action in ("cancel", "raise"):
            def interrupt(prefix):
                if len(prefix) == 24:
                    if action == "raise":
                        raise RuntimeError("Scoring failed")
                    detector.cancel()
                return A

            detector = Stream(interrupt)
            src = movement()
            feed(detector, src[:-1])
            if action == "raise":
                with self.assertRaises(RuntimeError):
                    detector.push(src[-1])
            else:
                self.assertFalse(detector.push(src[-1]))
            self.assertEqual(detector.tick, 0)
            self.assertFalse(detector.votes)
            self.assertFalse(feed(detector, [src[-1]] * SETTLE))

    def test_reject_invalid_input_before_advancing(self):
        for invalid in ([], pose(float("nan")), pose(1.1), pose(True)):
            with self.assertRaises(ValueError):
                self.detector.push(invalid)
        self.assertEqual(self.detector.tick, 0)
        for wait in (0, True, 1.5):
            with self.assertRaises(ValueError):
                Stream(lambda _: A, wait)
