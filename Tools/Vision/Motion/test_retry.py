"""Synthetic lifecycle and causal boundary checks for the retry experiment."""
import unittest
from types import SimpleNamespace

import retry_study as study
from retry import EXTENDED, FAST, Retry
from stream import Event, LIMIT, REJECTIONS, SETTLE, Vote
from test_stream import A, B, WEAK, feed, movement, pose


class RetryTests(unittest.TestCase):
    def test_strict_only_and_no_second_call_on_later_confirmation(self):
        src = movement()
        for tail, expected in (((A, WEAK, A), FAST), ((A, A, WEAK), SETTLE),
                               ((WEAK, WEAK, A), SETTLE), ((A, B, A), None),
                               ((A, A, Vote(None, None)), None)):
            def score(prefix):
                return tail[len(prefix) - 22] if len(prefix) >= 22 else WEAK

            calls = feed(Retry(score), src + [src[-1]] * 50)
            self.assertEqual(calls, [Event(24 + expected, "fast", "a")] if expected else [])

    def test_reserved_outputs_and_missing_votes_cannot_become_events(self):
        src = movement()
        for label in (None, *REJECTIONS):
            detector = Retry(lambda _: Vote(label, label))
            self.assertFalse(feed(detector, src + [src[-1]] * 40))

    def test_reserved_outputs_do_not_end_an_unresolved_segment(self):
        src = movement()
        for label in (None, *REJECTIONS):
            for pause in (4, 14, 24):
                for weak in (Vote(label, label), Vote("a", label), Vote(label, "a")):
                    detector = Retry(lambda p: weak if len(p) < 30 else A, extended=pause == 24)
                    frames = src + [src[-1]] * pause + src + [src[-1]] * 14
                    calls = feed(detector, frames)
                    self.assertEqual([e.tick for e in calls], [48 + pause + FAST])

    def test_identical_prefix_no_lookahead(self):
        src = movement()
        for quiet in (FAST - 1, FAST):
            prefix = src + [src[-1]] * quiet
            for extended in (False, True):
                expected = feed(Retry(lambda _: A, extended), prefix)
                self.assertEqual(len(expected), int(quiet == FAST))
                for suffix in (movement(37), [None] * 10, [src[-1]] * 24):
                    events = feed(Retry(lambda _: A, extended), prefix + suffix)
                    self.assertEqual([e for e in events if e.tick <= len(prefix)], expected)

    def test_same_id_requires_new_onset_and_can_repeat(self):
        src = movement()
        for gap in (3, 4, 5, 13, 14, 15):
            frames = src + [src[-1]] * gap + src + [src[-1]] * SETTLE
            calls = feed(Retry(lambda _: A), frames)
            ticks = [24 + FAST] if gap >= FAST else []
            self.assertEqual([e.tick for e in calls], ticks + [48 + gap + FAST])

    def test_only_unresolved_motion_can_wait_longer(self):
        src = movement()
        for pause in (19, 20, 24, 25, 26):
            for extended in (False, True):
                detector = Retry(lambda p: A if len(p) > 40 else WEAK, extended)
                frames = src + [src[-1]] * pause + src + [src[-1]] * FAST
                calls = feed(detector, frames)
                self.assertEqual(len(calls), int(pause < (EXTENDED if extended else 20)))
                if calls:
                    self.assertEqual(calls[0].tick, len(frames))

    def test_cancel_and_failed_callback_cannot_emit_an_old_label(self):
        src = movement()
        for action in ("manual", "callback", "failure"):
            def score(p):
                if len(p) == len(src):
                    if action == "callback":
                        detector.cancel()
                    if action == "failure":
                        raise RuntimeError("Scoring failed")
                return A

            detector = Retry(score)
            if action == "failure":
                with self.assertRaises(RuntimeError):
                    feed(detector, src)
            else:
                self.assertFalse(feed(detector, src))
                if action == "manual":
                    feed(detector, [src[-1]] * 3)
                    detector.cancel()
            self.assertEqual(detector.tick, 0)
            self.assertFalse(feed(detector, [src[-1]] * 30))

    def test_tracked_loss_clears_pending_vote_and_drift_cannot_restore_it(self):
        src = movement(other=.7)
        drift = [pose(x, .7) for x in (.42, .4248, .4296)]
        for loss in ([None], [pose(None, .7)], [None] * 3):
            detector = Retry(lambda _: A)
            frames = src + [src[-1]] * 3 + loss + drift + [drift[-1]] * 30
            self.assertFalse(feed(detector, frames))
            self.assertEqual(len(feed(detector, src + [src[-1]] * FAST)), 1)

    def test_bounded_prefix_and_overflow(self):
        for n in (LIMIT, LIMIT + 1, LIMIT * 3):
            lengths = []
            src = movement(n)
            detector = Retry(lambda p: lengths.append(len(p)) or A, extended=True)
            calls = feed(detector, src + [src[-1]] * 40)
            self.assertEqual(max(lengths), LIMIT)
            self.assertEqual(len(calls), int(n == LIMIT))


class RetryStudyTests(unittest.TestCase):
    def setUp(self):
        self.sources = [("a", movement(40)), ("b", movement(41))]
        self.cases = dict(study.fixtures(self.sources, 0, 1))

    def test_jitter_and_separator_windows_are_matched(self):
        for kind in ("same", "different"):
            for gap in (3, 4, 5, 13, 14, 15):
                frames, (left, right) = self.cases[kind + str(gap)]
                self.assertEqual(left.stop + 1, right.start)
                self.assertEqual(left.end + gap, left.stop)
                self.assertEqual(right.stop, len(frames))
                self.assertEqual(frames[right.start - 1:right.end], self.sources[int(kind == "different")][1])
                if gap in (4, 14):
                    noisy, windows = self.cases[kind + str(gap) + "Noise"]
                    self.assertEqual(windows, [left, right])
                    self.assertEqual(noisy[:left.end], frames[:left.end])
                    self.assertNotEqual(noisy[left.end:left.stop], frames[left.end:left.stop])
                    self.assertEqual(noisy[left.stop:], frames[left.stop:])

    def test_pause_negative_and_hand_loss(self):
        for key in ("pause4", "noisyPause4"):
            frames, (trial,) = self.cases[key]
            self.assertEqual(trial.stop, len(frames))
            self.assertEqual(trial.cut(.75), trial.start + 30 + 4 - 1)
            calls = study.replay(lambda _: A, frames)
            result = study.summarize(key, [(calls, [trial])])
            self.assertEqual(result["retain"]["clean"], 1)
            self.assertEqual(result["fast"]["duringPause"], 1)
            self.assertEqual(result["fast"]["extra"], 1)
            self.assertEqual(result["paired"]["fast"]["lost"], 1)
        frames, (trial,) = self.cases["handLoss"]
        self.assertTrue(all(p is None for p in frames[trial.end + 2][:42]))
        self.assertFalse(study.replay(lambda _: A, frames))
        event = Event(trial.end + 3, "fast", "a")
        result = study.summarize("handLoss", [([event], [trial])])
        self.assertEqual(result["fast"]["fromLoss"], 1)

    def test_paired_replay_uses_tuning_only(self):
        rows = [(SimpleNamespace(part="tuning", label=k), src) for k, src in
                self.sources + [(study.base.BACKGROUND, [None] * 30)]]
        result = study.compare(lambda _: A, rows)
        self.assertEqual(result, study.compare(lambda _: A, rows))
        self.assertEqual(result["trials"]["same4"]["paired"]["fast"]["gained"], 1)
        self.assertFalse(any(result["backgroundEvents"].values()))
        rows[0][0].part = "train"
        with self.assertRaises(ValueError):
            study.compare(lambda _: A, rows)
