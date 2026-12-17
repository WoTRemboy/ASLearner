"""Synthetic checks for isolated source-class ranking."""
import json
import unittest

import numpy as np

import recognition


def clip(direction, length=20):
    x = np.full((length, 59, 2), np.nan)
    x[:, (44, 47)] = [[.3, .5], [.7, .5]]
    x[:, 0, 0] = .5 + direction * np.linspace(-.17, .17, length)
    x[:, 0, 1] = .45
    x[:, 1:21] = x[:, 0:1] + [.01, -.06]
    return x


class RecognitionTests(unittest.TestCase):
    def setUp(self):
        self.examples = [("left", "private1", clip(-1)), ("right", "private2", clip(1))]
        self.model = recognition.fit(self.examples)

    def test_opposite_motion_after_rescale_and_retiming(self):
        for direction, label in [(-1, "left"), (1, "right")]:
            query = .8 * clip(direction, 37) + [.14, .08]
            query[12:14] = np.nan
            scores = recognition.score(self.model, query)
            self.assertGreater(scores[label], min(scores.values()))

    def test_no_velocity_across_gaps(self):
        points = np.zeros((12, 2, 2))
        points[5] = np.nan
        points[6:] = .5
        motion = recognition._motion(points)
        self.assertTrue(np.isfinite(motion).any())
        np.testing.assert_equal(np.nan_to_num(motion), np.zeros_like(motion))

    def test_json_roundtrip_and_background_exclusion(self):
        serialized = json.dumps(self.model, allow_nan=False)
        self.assertNotIn("private", serialized)
        with_background = self.examples + [("no_event", "private3", clip(0))]
        self.assertEqual(self.model, recognition.fit(with_background))
        prepared = recognition.prepare(json.loads(serialized))
        self.assertEqual(recognition.score(prepared, clip(1)),
                         recognition.score(self.model, clip(1)))

    def test_no_hand_and_too_short(self):
        x = clip(1)
        x[:, :42] = np.nan
        self.assertEqual(recognition.score(self.model, x), {})
        self.assertEqual(recognition.score(self.model, clip(1, 1)), {})
        with self.assertRaises(ValueError):
            recognition.fit([("empty", "private3", x)] + self.examples[:1])

    def test_distinct_handshapes_with_identical_wrist_path(self):
        extended, closed = clip(1), clip(1)
        extended[:, 8, 1] -= .08
        model = recognition.fit([("open", "a", extended), ("closed", "b", closed)])
        for query, label in [(extended, "open"), (closed, "closed")]:
            scores = recognition.score(model, query)
            self.assertGreater(scores[label], min(scores.values()))


if __name__ == "__main__":
    unittest.main()
