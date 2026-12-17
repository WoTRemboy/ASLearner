"""Synthetic tests of exposure handling and pair count verification."""

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import cohort
import holdout


class ScreeningTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.parts = {}
        self.audit = []
        self.scratch = self.root / "scratch"
        self.scratch.mkdir()
        for i, (part, assignment) in enumerate((("dev", "train"), ("extra", "train"),
                                                  ("holdout", "test"))):
            key = f"{i:05d}"
            self.parts[part] = {key: (None, assignment, None, None, None)}
            raw = bytes([i])
            (self.root / part).mkdir()
            (self.root / part / (key + ".mp4")).write_bytes(raw)
            self.audit.append(dict(clip=key, sha256=cohort.sha(raw), partition=assignment))
        self.pins = {"00001": self.audit[1]["sha256"]}
        self.test = [self.audit[2]]

    def bind(self):
        with patch.object(holdout, "EXPOSURES", cohort.sha(cohort.canonical(self.audit))):
            return holdout.bound_inputs(self.root, self.parts, self.pins, self.test, self.scratch)

    def test_complete_exposure_includes_extra_reference(self):
        self.assertEqual(self.bind(), self.audit)

    def test_development_copy_of_test_rejected_even_without_same_name(self):
        (self.root / "dev/00000.mp4").write_bytes(bytes([2]))
        self.audit[0]["sha256"] = self.audit[2]["sha256"]
        with self.assertRaises(ValueError):
            self.bind()

    def test_changed_production_lock_rejected(self):
        self.pins["00001"] = "0"*64
        with self.assertRaises(ValueError):
            self.bind()

    def test_clear_result_requires_every_pair(self):
        report = dict(developmentClips=1225, testClips=181, crossPairs=221725,
                      withinTestPairs=16290, crossFlagged=0, withinTestFlagged=0, flagged=0)
        with patch.object(holdout, "bound_inputs", return_value=self.audit):
            for case in [report, {**report, "flagged": 1}, {**report, "crossPairs": 221724}]:
                with tempfile.TemporaryDirectory(dir=self.root) as tmp, \
                        patch.object(holdout.subprocess, "check_output", return_value=json.dumps(case)):
                    args = ("local", self.root, self.parts, self.pins, self.test, Path(tmp))
                    if case == report:
                        self.assertEqual(holdout.screen(*args), report)
                    else:
                        with self.assertRaises(ValueError):
                            holdout.screen(*args)


if __name__ == "__main__":
    unittest.main()
