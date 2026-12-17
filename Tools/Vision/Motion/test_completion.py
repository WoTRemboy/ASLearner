"""Synthetic checks only. No recordings or class labels required."""
import json
import unittest

import numpy as np

import completion


def motion(n, offset=0.):
    seq = np.full((n, 59, 2), np.nan)
    seq[:, 44] = [.7, .5]
    seq[:, 47] = [.3, .5]
    t = np.linspace(0, 1, n)
    seq[:, 0, 0] = .25 + .2 * (1 - np.cos(np.pi * t)) + offset
    seq[:, 0, 1] = .6 - .25 * np.sin(np.pi * t) ** 2
    return seq


class CompletionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.samples = [("gesture", "alias", motion(n)) for n in (20, 26, 35, 42, 55)]
        cls.model = completion.fit(cls.samples)

    def test_cut_and_held(self):
        seq = motion(39, .02)
        full = completion.score(self.model, seq)
        held = seq.copy()
        held[20:] = seq[19]
        for control in (seq[:10], seq[:20], seq[:30], held):
            self.assertLess(completion.score(self.model, control), full)

    def test_equal_duration_abrupt_stop(self):
        full = completion.score(self.model, motion(24))
        cut = completion.score(self.model, motion(48)[:24])
        self.assertGreater(full, cut)

    def test_json_and_background(self):
        model = completion.fit(self.samples + [("no_event", "ignored", motion(31))])
        encoded = json.dumps(model, allow_nan=False)
        self.assertNotIn("alias", encoded)
        self.assertNotIn("gesture", encoded)
        self.assertEqual(self.model, json.loads(encoded))
        with self.assertRaises(ValueError):
            completion.fit([("no_event", "ignored", motion(31))])

    def test_body_wrist_fallback_never_bridges_detectors(self):
        seq = motion(20)
        seq[:, 46] = seq[:, 0]
        seq[-1, 0] = np.nan
        self.assertIsNotNone(completion.score(self.model, seq))
        seq[-2, 46] = np.nan
        self.assertIsNone(completion.score(self.model, seq))
        seq[-2, 46] = seq[-2, 0]
        seq[:, :42] = np.nan
        self.assertIsNone(completion.score(self.model, seq))

    def test_held_prefix_uses_only_the_observed_half(self):
        seq = motion(21)
        seq[4] = np.nan
        held = list(completion._cuts(seq))[2]
        np.testing.assert_equal(held[:11], seq[:11])
        seq[11:] = np.nan
        np.testing.assert_equal(held, list(completion._cuts(seq))[2])
        seq[10] = np.nan
        self.assertEqual(len(list(completion._cuts(seq))), 3)

    def test_motion_boundary(self):
        seq = motion(12)
        seq[:, 0] = 0.
        seq[-1, 0, 1] = 1e-6 * .4
        seq[:, 44] = np.nan
        self.assertIsNone(completion.score(self.model, seq))

    def test_gaps_and_no_motion(self):
        seq = motion(40)
        seq[15] = np.nan
        self.assertTrue(0 <= completion.score(self.model, seq) <= 1)
        seq[-2, :42] = np.nan
        self.assertIsNone(completion.score(self.model, seq))
        self.assertIsNone(completion.score(self.model, seq[:-1]))
        self.assertIsNone(completion.score(self.model, seq[:4]))
        seq[:15] = seq[0]
        seq[16:] = seq[-1]
        self.assertIsNone(completion.score(self.model, seq))
        seq[:, :42] = np.nan
        self.assertIsNone(completion.score(self.model, seq))


if __name__ == "__main__":
    unittest.main()
