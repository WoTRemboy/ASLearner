"""Exercise the shared coordination protocol without touching any live work."""
import sqlite3
import tempfile
import threading
import unittest
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from pathlib import Path
from unittest.mock import patch

import coordinate


class CoordinationTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.base = Path(folder.name).resolve()
        self.db = self.base / "test.sqlite3"
        self.a, self.b = self.base / "a", self.base / "b"
        self.a.mkdir()
        self.b.mkdir()

    def call(self, *args, root=None):
        parsed = coordinate.parser().parse_args(args)
        with closing(sqlite3.connect(self.db)) as db:
            return coordinate.run(db, root or self.a, parsed)

    def test_linked_checkouts_resolve_one_store(self):
        common = self.a / ".git"
        with patch.object(coordinate.subprocess, "check_output",
                          side_effect=map(str, [self.a, common, self.b, common])):
            root1, db1 = coordinate.checkout()
            root2, db2 = coordinate.checkout()
        self.assertNotEqual(root1, root2)
        self.assertEqual(db1, db2)
        self.assertEqual(db1.parent.parent, self.a)
        self.assertFalse(db1.parent.exists())

    def test_one_writer_per_checkout_and_no_partial_claims(self):
        self.call("claim", "ios", "git:ASLearner/Core")
        with self.assertRaises(coordinate.Conflict):
            self.call("claim", "qa", "git:Tests")
        with self.assertRaises(coordinate.Conflict):
            self.call("claim", "ml", "git:aslearner/core/Types.swift", "jira:KAN-12", root=self.b)
        self.call("claim", "qa", "git:ASLearner/CoreTests", "jira:KAN-12", root=self.b)
        with self.assertRaises(coordinate.Conflict):
            self.call("claim", "lead", "git:ASLearner", root=self.base)

    def test_only_one_team_gets_the_master(self):
        barrier = threading.Barrier(2)

        def compete(owner):
            barrier.wait(timeout=5)
            try:
                return self.call("claim", owner, "figma:aslearner/identity/tutor")["owner"]
            except coordinate.Conflict:
                return None

        with ThreadPoolExecutor(max_workers=2) as pool:
            result = list(pool.map(compete, ["art", "ux"]))
        self.assertEqual(result.count(None), 1)
        with self.assertRaises(coordinate.Conflict):
            self.call("claim", "other", "figma:aslearner/identity/tutor/hand")
        self.call("claim", "other", "figma:aslearner/frames/lesson")

    def test_page_aliases_and_old_release(self):
        page = "notion:12345678-1234-1234-1234-123456789012"
        key = self.call("claim", "product", page)["ticket"]
        with self.assertRaises(coordinate.Conflict):
            self.call("claim", "ux", page.replace("-", ""))
        with self.assertRaises(coordinate.Conflict):
            self.call("release", "ux", key)
        self.call("release", "product", key)
        self.call("claim", "product", page)
        with self.assertRaises(coordinate.Conflict):
            self.call("release", "product", key)
        self.assertEqual(len(self.call("list")), 1)

    def test_no_path_aliases(self):
        (self.a / "Alias").symlink_to(self.b)
        for invalid in ("git:../x", "git:/absolute", "git:Alias/x", "git:Docs/*", "git:.git/HEAD",
                        "git:A//B", "bad:key", "notion:wiki", "jira:other"):
            with self.subTest(resource=invalid), self.assertRaises(ValueError):
                self.call("claim", "ios", invalid)

    def test_read_after_rejected_first_write(self):
        with self.assertRaises(ValueError):
            self.call("claim", "art", "git:../Docs")
        self.assertEqual(self.call("list"), [])
        self.assertEqual(self.call("inbox", "art"), [])

    def test_readers_never_initialise_or_write(self):
        with patch.object(coordinate, "checkout", return_value=(self.a, self.db)), \
                patch.object(coordinate.sys, "argv", ["coordinate.py", "list"]), \
                patch("builtins.print") as output:
            self.assertEqual(coordinate.main(), 0)
            output.assert_called_once_with("[]")
        self.assertFalse(self.db.exists())
        self.call("claim", "art", "figma:tutor")
        self.call("send", "art", "ux", "poses", "1", "Draft")
        with closing(sqlite3.connect(self.db)) as db:
            db.execute("PRAGMA query_only = ON")
            for command in (["list"], ["inbox", "ux"]):
                args = coordinate.parser().parse_args(command)
                self.assertEqual(len(coordinate.run(db, self.a, args)), 1)

    def test_topic_alias_cannot_bypass_a_new_revision(self):
        self.call("send", "art", "ux", "tutor/poses", "1", "Draft")
        self.call("send", "art", "ux", "Tutor/Poses/", "2", "Update")
        with self.assertRaises(coordinate.Conflict):
            self.call("ack", "art", "ux", "tutor/poses", "1")
        self.call("ack", "art", "ux", "TUTOR/poses", "2")
        self.assertEqual(len(self.call("inbox", "ux")), 1)

    def test_late_and_repeated_handoffs(self):
        route = ("art", "ux", "KAN-93")
        self.call("send", *route, "2", "Tutor v2")
        self.assertEqual(self.call("ack", *route, "2")["status"], "acknowledged")
        self.assertEqual(self.call("send", *route, "2", "Tutor v2")["status"], "duplicate")
        self.assertEqual(self.call("ack", *route, "2")["status"], "already acknowledged")
        for revision in ("1", "2"):
            with self.assertRaises(coordinate.Conflict):
                self.call("send", *route, revision, "different")
        self.assertTrue(self.call("inbox", "ux")[0]["accepted"])
        self.call("send", *route, "3", "Tutor v3")
        with self.assertRaises(coordinate.Conflict):
            self.call("ack", *route, "2")
        self.assertFalse(self.call("inbox", "ux")[0]["accepted"])
        self.assertEqual(self.call("inbox", "another-team"), [])


if __name__ == "__main__":
    unittest.main()
