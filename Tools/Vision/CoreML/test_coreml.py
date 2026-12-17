"""Synthetic KAN-103 checks. No approved source recordings or weights required."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock

import numpy as np

import coreml_export as core
from coreml_export import decision, temporal
import parity


def pair(old=.43, new=.45, ticks=21, resumed=True):
    item = decision.Evidence("A", "A", old, ticks)
    return item, item._replace(ending=new), resumed


class PolicyTests(unittest.TestCase):
    def test_terminal_minimum_and_both_cutoffs(self):
        self.assertEqual(core.classify(pair(ticks=20)), decision.INCOMPLETE)
        self.assertEqual(core.classify(pair()), "A")
        self.assertEqual(core.classify(pair(old=np.nextafter(.43, 0.))), decision.INCOMPLETE)
        self.assertEqual(core.classify(pair(new=np.nextafter(.45, 0.))), decision.INCOMPLETE)
        self.assertEqual(core.classify(pair(new=.55, resumed=False)), "A")
        self.assertEqual(core.classify(pair(new=np.nextafter(.55, 0.), resumed=False)), decision.INCOMPLETE)
        self.assertEqual(core.classify(pair(new=None)), decision.INSUFFICIENT)

    def test_v2_threshold_equalities(self):
        rules = dict(background_ratio=1.5, maximum_roughness=.08, minimum_margin=0.)
        self.assertEqual(temporal._decide(("A", .1, .08, 1.5), **rules), "A")
        for row in ((0., .08, 1.5), (.1, np.nextafter(.08, 1.), 1.5),
                    (.1, .08, np.nextafter(1.5, 0.))):
            self.assertEqual(temporal._decide(("A", *row), **rules), temporal.UNKNOWN)

    def test_aggregation_matches_variable_prototype_groups(self):
        cfg = dict(counts=dict(A=2, B=4, no_event=3))
        scores = np.array([3., 2., 5., 6., 7., 4., 1., 9., 7.])
        label, margin, roughness, ratio = core.rank(cfg, scores, .07)
        self.assertEqual((label, roughness), ("A", .07))
        self.assertAlmostEqual(ratio, 7. / 2.3)
        self.assertAlmostEqual(margin, (4.5 - 2.3) / 4.5)

    def test_threshold_rank_order_preserves_neighboring_doubles(self):
        cuts = [[], [.23, .5, 1.]] + [[] for _ in range(63)]
        for value in cuts[1]:
            for x in (np.nextafter(value, -np.inf), value, np.nextafter(value, np.inf)):
                rank = core.ranks(cuts, np.full(65, x))[1]
                self.assertEqual(rank <= cuts[1].index(value), x <= value)
        with self.assertRaises(ValueError):
            core.ranks(cuts, np.full(65, np.nan))

    def test_native_tree_equality_and_shared_features(self):
        tree, cuts = core.ending({"trees": [[0, .23, 2., -3.], [0, .5, 1., -2.]]})
        model = core.ct.models.MLModel(tree, compute_units=core.ct.ComputeUnit.CPU_ONLY)
        for x, expected in ((.23, 3.), (np.nextafter(.23, 1.), -2.), (.5, -2.), (.6, -5.)):
            ranks = core.ranks(cuts, np.full(65, x))
            self.assertEqual(model.predict({"ranks": ranks})["value"], expected)

    def test_exact_score_tolerance(self):
        from collections import Counter
        stats = {k: Counter() for k in ("count", "maxAbsolute", "outside")}
        parity.compare_numbers(stats, "x", [0., 0.], [core.TOLERANCE, np.nextafter(core.TOLERANCE, 1.)])
        self.assertEqual(stats["outside"]["x"], 1)
        with self.assertRaises(ValueError):
            parity.compare_numbers(stats, "x", [1.], [np.inf])

    def test_missing_and_malformed_frames(self):
        api = core.Predictor({}, Mock(), Mock())
        self.assertEqual(api.predict([None] * 21), temporal.INSUFFICIENT)
        for bad in ([None] * 257, [[None] * 58], [[(np.nan, .5)] * 59], [[(-.1, .1)] * 59]):
            self.assertIsNone(api.predict(bad))
        api.net.predict.assert_not_called()
        with self.assertRaises(ValueError):
            list(parity.probes([(Mock(part="train"), [])]))

    def test_failed_inference_cannot_yield_a_label(self):
        frames = [[(.1 + .01 * t, .5)] * 59 for t in range(24)]
        api = core.Predictor({}, Mock(), Mock())
        api.net.predict.side_effect = RuntimeError("inference unavailable")
        with unittest.mock.patch.object(core, "embedding", return_value=None), \
                unittest.mock.patch.object(core.endpoint, "_features", return_value=None):
            self.assertIsNone(api.predict(frames))
        api.net.predict.assert_called_once()


class BundleTests(unittest.TestCase):
    def test_corrupt_missing_and_incompatible(self):
        with tempfile.TemporaryDirectory() as path:
            base = Path(path).resolve()
            data = [b"model", b"tree", core.encode({"labels": ["A", "B"]})]
            manifest = dict(contract=core.CONTRACT, sources=core.source_digests(),
                            files={k: core.digest(v) for k, v in zip(core.FILES, data)})
            raw = core.encode(manifest)
            pin = core.digest(raw)
            self.assertIsNone(core.available(base, pin))
            (base / "manifest.json").write_bytes(raw)
            for name, payload in zip(core.FILES, data):
                (base / name).write_bytes(payload)
            # Matched file digests cannot override the independently pinned label map.
            self.assertIsNone(core.available(base, pin))
            self.assertIsNone(core.available(base, "0" * 64))
            (base / core.FILES[0]).write_bytes(b"broken")
            self.assertIsNone(core.available(base, pin))
            (base / core.FILES[0]).unlink()
            (base / core.FILES[0]).symlink_to(base / core.FILES[1])
            self.assertIsNone(core.available(base, pin))
