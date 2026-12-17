"""Synthetic split tests. No private files or network required."""

import io
import json
import unittest
from contextlib import redirect_stderr
from pathlib import Path
from unittest.mock import patch

from split_slovo import BACKGROUND, PARTS, main, plan


class SplitTests(unittest.TestCase):
    def setUp(self):
        self.rows = []
        self.clips = []
        self.exposed = []
        self.sources = {}

    def add(self, actor, label, *, exposed=False, fingerprint=None, train=True):
        index = len(self.rows)
        take = f"synthetic-take-{index}"
        member = ("train/" if train else "test/") + take + ".mp4"
        self.rows.append(dict(user_id=actor, text=label, train=str(train), attachment_id=take))
        if label != BACKGROUND:
            self.clips.append(dict(archiveMember=member, label=label, bytes="42",
                                   crc32=f"{fingerprint or index + 1:08x}"))
        if exposed:
            self.exposed.append({"member": member})
        return member

    def populate(self):
        for number, label in enumerate(("alpha", "beta")):
            credited = self.add("synthetic-author", label, exposed=True)
            self.sources[number] = (label, "credited", credited)
        for i in range(8):
            actor = f"synthetic-signer-{i}"
            self.add(actor, "alpha")
            self.add(actor, "beta", train=False)
            self.add(actor, "other")
            self.add(actor, BACKGROUND, train=False)

    def run_plan(self):
        return plan(self.sources, self.rows, self.clips, self.exposed)

    def test_all_labels_and_background_follow_the_same_signer(self):
        self.populate()
        split, report = self.run_plan()
        self.assertEqual(len(split), len(self.rows))
        self.assertEqual(set(split), set(PARTS))
        for start in range(2, len(split), 4):
            self.assertEqual(len(set(split[start:start+4])), 1)
        for part in report["partitions"].values():
            self.assertEqual(part["missing_classes"], [])
            self.assertGreater(part["no_event"], 0)
            self.assertGreaterEqual(part["min_signers_per_class"], 2)
        self.assertNotIn("synthetic-", json.dumps(report))
        self.assertFalse(report["content_duplicates_verified"])

    def test_support_counts_clips_separately_from_signers(self):
        member = self.add("one", "same", exposed=True)
        self.add("one", "same")
        self.sources[12] = ("same", "credited", member)
        _, report = self.run_plan()
        parts = report["partitions"]
        self.assertEqual(parts["train"]["by_class"]["12"], {"clips": 2, "signers": 1})
        for part in ("tuning", "test"):
            self.assertEqual(parts[part]["by_class"]["12"], {"clips": 0, "signers": 0})

    def test_references_and_transitive_duplicate_links_lock_whole_groups(self):
        self.populate()
        self.add("pilot", "noncourse", exposed=True, fingerprint=100)
        self.add("middle", "other", fingerprint=100)
        self.add("middle", "beta", fingerprint=101)
        self.add("end", "alpha", fingerprint=101, train=False)
        self.add("end", BACKGROUND)
        self.add("alternate", "alpha", exposed=True)
        self.add("alternate", "beta")
        split, report = self.run_plan()
        self.assertEqual(set(split[:2] + split[-7:]), {"train"})
        self.assertEqual(report["reference_clips_locked"], 4)
        self.assertEqual(report["reference_groups_locked"], 3)
        self.assertEqual(report["repeated_size_crc_pairs"], 2)

    def test_order_independence_and_replay(self):
        self.populate()
        split, report = self.run_plan()
        self.assertEqual(self.run_plan(), (split, report))
        self.rows.reverse()
        self.clips.reverse()
        self.exposed.reverse()
        reversed_split, reversed_report = self.run_plan()
        self.assertEqual(split, reversed_split[::-1])
        self.assertEqual(report["partitions"], reversed_report["partitions"])

    def test_reports_sparse_and_missing_classes_without_relaxing_locks(self):
        member = self.add("only", "alpha", exposed=True)
        self.sources[7] = ("alpha", "credited", member)
        split, report = self.run_plan()
        self.assertEqual(split, ("train",))
        self.assertEqual(report["partitions"]["train"]["single_signer_classes"], [7])
        for part in ("tuning", "test"):
            self.assertEqual(report["partitions"][part]["missing_classes"], [7])
            self.assertEqual(report["partitions"][part]["no_event"], 0)

    def test_rejects_unknown_or_ambiguous_inputs(self):
        self.populate()
        self.exposed.pop()
        with self.assertRaisesRegex(ValueError, "Unprotected"):
            self.run_plan()
        self.clips.pop()
        with self.assertRaisesRegex(ValueError, "Incomplete"):
            self.run_plan()
        self.rows[0]["user_id"] = " "
        with self.assertRaisesRegex(ValueError, "Invalid annotation"):
            self.run_plan()

    def test_wrong_revision_does_not_log_private_paths_or_clip_data(self):
        stderr = io.StringIO()
        with patch("sys.argv", ["split", "private-records", "private-table", "private-json"]), \
             patch("split_slovo.course", return_value={}), \
             patch.object(Path, "read_bytes", return_value=b"private-clip"), \
             redirect_stderr(stderr), self.assertRaises(SystemExit) as error:
            main()
        self.assertEqual(error.exception.code, 1)
        self.assertIn("ValueError", stderr.getvalue())
        self.assertNotIn("private-", stderr.getvalue())
