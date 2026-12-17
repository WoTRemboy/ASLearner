"""Synthetic endpoint checks. No recorded labels or trained weights."""
import json
import unittest

import numpy as np

import completion
import endpoint


def reach(n):
    x = np.full((n, 59, 2), np.nan)
    x[:, (44, 47)] = [[.7, .5], [.3, .5]]
    phase = np.linspace(0, np.pi, n)
    x[:, 0, 0] = .45 - .15 * np.cos(phase)
    x[:, 0, 1] = .62 - .23 * np.sin(phase) ** 2
    return x


class EndpointTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = [("gesture", "private", reach(n)) for n in (20, 26, 35, 42, 55)]
        cls.model = endpoint.fit(cls.data)

    def test_restart_requires_observed_motion_after_a_real_interval(self):
        x = reach(46)
        seq = np.concatenate((x[:20], np.repeat(x[19:20], 6, axis=0), x[20:]))
        self.assertTrue(endpoint.resumed(seq))
        # Tiny nonzero movements inside the quiet span are tolerated.
        seq[21:25, 0, 0] += .0001
        self.assertTrue(endpoint.resumed(seq))
        self.assertFalse(endpoint.resumed(seq[:26]))
        self.assertFalse(endpoint.resumed(seq[:33]))
        self.assertFalse(endpoint.resumed(x))
        self.assertFalse(endpoint.resumed(np.repeat(x[:1], 35, axis=0)))
        for position in (22, 26, 44):
            gap = seq.copy()
            gap[position] = np.nan
            self.assertFalse(endpoint.resumed(gap))
        hidden = seq.copy()
        hidden[:, 21] = [.4, .4]
        self.assertTrue(endpoint.resumed(hidden))
        hidden[28:, 0] = np.nan
        self.assertFalse(endpoint.resumed(hidden))
        switched = seq.copy()
        switched[25:, 21] = switched[25:, 0]
        switched[25:, 0] = np.nan
        self.assertFalse(endpoint.resumed(switched))

    def test_ordering_and_same_length(self):
        x = reach(39)
        full = endpoint.score(self.model, x)
        for control in completion._cuts(x):
            self.assertLess(endpoint.score(self.model, control), full)
        self.assertLess(endpoint.score(self.model, reach(78)[:39]), full)

    def test_no_motion_through_gap_or_across_detectors(self):
        x = reach(24)
        x[10] = np.nan
        self.assertIsNotNone(endpoint.score(self.model, x))
        x[:10] = x[0]
        x[11:] = x[-1]
        self.assertIsNone(endpoint.score(self.model, x))
        self.assertEqual(endpoint._activity(x[:, :1])[:3], [0., 0., 0.])
        x = reach(24)
        x[-1, 46], x[-1, 0] = [.4, .4], np.nan
        self.assertIsNone(endpoint.score(self.model, x))
        x[-2, 46] = [.41, .4]
        self.assertIsNotNone(endpoint.score(self.model, x))
        x[:, :42] = np.nan
        self.assertIsNone(endpoint.score(self.model, x))

    def test_too_short_static_and_missing_end(self):
        x = reach(26)
        for seq in (x[:4], np.repeat(x[:1], 20, axis=0)):
            self.assertIsNone(endpoint.score(self.model, seq))
        x[-2] = np.nan
        self.assertIsNone(endpoint.score(self.model, x))

    def test_articulation_with_stationary_wrist(self):
        x = reach(32)
        x[:, 8] = x[:, 0]
        x[:, 0] = [.5, .5]
        x[:, 5] = [.51, .48]
        self.assertTrue(np.isfinite(endpoint._features(x)).all())
        self.assertIsNotNone(endpoint.score(self.model, x))
        x[:, 8] = x[0, 8]
        self.assertIsNone(endpoint.score(self.model, x))

    def test_finite_json_and_background_exclusion(self):
        encoded = json.dumps(self.model, allow_nan=False)
        self.assertNotIn("gesture", encoded)
        self.assertNotIn("private", encoded)
        background = [("no_event", "ignored", reach(28))]
        self.assertEqual(endpoint.fit(self.data + background), json.loads(encoded))
        with self.assertRaises(ValueError):
            endpoint.fit(background)


if __name__ == "__main__":
    unittest.main()
