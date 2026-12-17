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

    def test_independent_policy_check(self):
        reference = dict(threshold=.43, minimumTicks=21)
        model = dict(threshold=.55, resumeFloor=.45)
        parity.check_policy(reference, model)
        for item in (reference, model):
            for field in item:
                with unittest.mock.patch.dict(item, {field: 0}), self.assertRaises(ValueError):
                    parity.check_policy(reference, model)

    def test_exact_identity_tie_preserves_previous_trace_without_accepting(self):
        frames = [[(.1 + .01 * t, .5)] * 59 for t in range(24)]
        cfg = dict(center=np.zeros(19), spread=np.ones(19), thresholds=dict(
            background_ratio=1.5, maximum_roughness=.08, minimum_margin=0.))
        api = core.Predictor(cfg, Mock(), Mock())
        api.net.predict.return_value = dict(costs=np.ones((317, 1)), identities=np.ones((1, 50)),
                                            previous=np.array([[.75]]))
        patch = unittest.mock.patch.object
        with patch(core, "embedding", return_value=np.zeros((1, 1000))), \
                patch(core, "rank", return_value=("A", .5, .01, 2.)), \
                patch(core.endpoint, "_features", return_value=np.zeros(65)), \
                patch(core.endpoint, "resumed", return_value=True):
            evidence = api.inspect(frames).evidence
        previous = decision.Evidence("A", temporal.UNKNOWN, .75, len(frames))
        self.assertEqual(evidence, (previous, previous, True))
        self.assertEqual(core.classify(evidence), temporal.UNKNOWN)
        api.trees.predict.assert_not_called()

    def test_missing_numeric_comparisons_block_parity(self):
        counts = dict(costs=507517, identity=80050, v3=1088, v4=1088)
        parity.check_coverage(counts)
        for field in counts:
            with self.assertRaises(ValueError):
                parity.check_coverage(dict(counts, **{field: counts[field] - 1}))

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
    def test_incompatible_types_fail_before_inference(self):
        array = core.ct.proto.FeatureTypes_pb2.ArrayFeatureType
        features = core.ct.proto.Model_pb2.Model()
        features.neuralNetwork.SetInParent()
        for collection, shapes in ((features.description.input, core.INPUTS),
                                   (features.description.output, core.OUTPUTS)):
            for name, shape in shapes.items():
                item = collection.add(name=name)
                item.type.multiArrayType.shape.extend(shape)
                item.type.multiArrayType.dataType = array.FLOAT32
        tree, _ = core.ending({"trees": [[0, .5, 1., -2.]]})
        patch = unittest.mock.patch.object
        with patch(core, "verify") as verify, patch(core.ct.models, "MLModel") as compile_model:
            def invoke():
                verify.return_value = ([spec.SerializeToString() for spec in (features, tree)], {})
                return core.available(None, None)
            self.assertIsNotNone(invoke())
            compile_model.reset_mock()
            features.description.input[0].type.multiArrayType.dataType = array.DOUBLE
            self.assertIsNone(invoke())
            features.description.input[0].type.multiArrayType.dataType = array.FLOAT32
            tree.description.output[0].type.int64Type.SetInParent()
            self.assertIsNone(invoke())
            compile_model.assert_not_called()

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
