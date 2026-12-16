import json
import tempfile
import unittest
from pathlib import Path

from audit_slovo import ENTRIES_SHA, audit, course, screen_holdout, table


class AuditTests(unittest.TestCase):
    def setUp(self):
        self.sources = {7: ("first", "7-b", "train/0.mp4")}
        self.entries = [{"classIndex": "7", "id": "slovo:007", "label": "first",
                         "signerCount": "9", "overlappingSignerCount": "1"}]
        self.clips = []
        for i in range(20):
            split = "train" if i < 15 else "test"
            self.clips.append({"id": "slovo:007", "label": "first", "split": split,
                               "archiveMember": f"{split}/{i}.mp4"})

    def test_current_course_has_50_distinct_training_references(self):
        sources = course()
        self.assertEqual(len(sources), 50)
        self.assertEqual(len({member for _, _, member in sources.values()}), 50)
        self.assertTrue(all(member.startswith("train/") for _, _, member in sources.values()))

    def test_aggregate_overlap_is_a_warning_and_cannot_clear_the_split(self):
        report = audit(self.sources, self.entries, self.clips)
        self.assertEqual(report["classes_within_label_overlap"], [7])
        self.assertEqual((report["train"], report["test"]), (15, 5))
        self.assertIsNone(report["cross_label_check"])
        self.assertNotIn("mp4", json.dumps(report))

    def test_wrong_source_or_test_take_fails(self):
        for label, member in [("other", "train/0.mp4"), ("first", "test/15.mp4")]:
            with self.assertRaises(ValueError):
                audit({7: (label, "7-a", member)}, self.entries, self.clips)

    def test_duplicate_or_missing_clip_fails(self):
        for clips in [self.clips[:-1], [*self.clips[:-1], self.clips[3]]]:
            with self.assertRaises(ValueError):
                audit(self.sources, self.entries, clips)

    def test_exclude_shared_signers_across_other_classes_and_background(self):
        self.sources[8] = ("second", "8-a", "train/second.mp4")
        rows = [
            ("seen", "first", "False"), ("other", "first", "False"),
            ("seen", "unrelated", "True"), ("control", "no_event", "True"),
            ("control", "second", "False"), ("seen", "no_event", "False"),
            ("new", "no_event", "False"), ("new", "unrelated", "False"),
        ]
        report = screen_holdout(self.sources, (
            {"user_id": signer, "text": label, "train": train} for signer, label, train in rows
        ))
        self.assertEqual(report, {
            "overlapping_signers": 2, "remaining_course_test_clips": 1,
            "classes_without_candidates": [8], "remaining_no_event_controls": 1,
        })

    def test_unusable_signer_or_split_fails(self):
        for signer, train in [("", "True"), ("  ", "False"), ("signer", "unknown")]:
            with self.assertRaises(ValueError):
                screen_holdout(self.sources, [{"user_id": signer, "text": "first", "train": train}])

    def test_unknown_source_revision_fails_before_parsing(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Entries.csv"
            path.write_bytes(b"private-data")
            with self.assertRaisesRegex(ValueError, "Unexpected metadata revision"):
                table(path, ENTRIES_SHA)


if __name__ == "__main__":
    unittest.main()
