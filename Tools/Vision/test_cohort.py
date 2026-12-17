"""Synthetic fixtures. No Slovo recordings or private paths required."""

import contextlib
import hashlib
import io
import json
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest.mock import patch

import cohort


class CohortTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name).resolve()
        self.videos = root / "videos"
        self.videos.mkdir()
        self.members = root / "members.json"
        self.output = root / "entries.json"
        for name in ("Entries.csv", "Clips.csv", "Local.csv", "annotations", "references"):
            (root / name).touch()
        self.args = (root, root / "annotations", root / "references",
                     self.members, self.videos, self.output)
        rows, clips, items = [], [], []
        self.parts = ["train", "test", "tuning", "train", "train", "train", "train"]
        for i, (text, actor, raw) in enumerate([
                ("a", "one", b"first"), ("a", "hidden", b"hidden"),
                ("a", "two", b"second"), ("no_event", "one", b"other"),
                ("no_event", "one", b"other"), ("b", "one", b"unused"),
                ("c", "one", b"unused")]):
            name = f"train/{i}.mp4"
            crc = f"{zlib.crc32(raw):08x}"
            rows.append(dict(attachment_id=str(i), text=text, user_id=actor,
                             train="True", length="12.0"))
            if text != "no_event":
                clips.append(dict(archiveMember=name, label=text, bytes=len(raw), crc32=crc))
            items.append((name, len(raw), crc))
            if self.parts[i] != "test":
                (self.videos / f"{i:05d}.mp4").write_bytes(raw)
        self.members.write_text(json.dumps([dict(path=p, size=s, crc32=c, extra=True)
                                            for p, s, c in reversed(items)]))
        data = ({7: ("a", "take", "train/0.mp4")}, rows, clips, [{"member": "train/0.mp4"}])
        self.report = dict(annotation_order_split_sha256=cohort.SPLIT_SHA, signer_overlap=0)
        expected = []
        for n, raw in [(0, b"first"), (2, b"second"), (3, b"other")]:
            signer = hashlib.sha256(("development-v1:" + rows[n]["user_id"]).encode()).hexdigest()
            expected.append(dict(clip=f"{n:05d}", partition=self.parts[n], signer=signer,
                                 group=signer, label="no_event" if n == 3 else "7",
                                 frames=12, sha256=hashlib.sha256(raw).hexdigest()))
        self.payload = json.dumps(expected, sort_keys=True, separators=(",", ":")).encode()
        for p in (patch.object(cohort.sl, "read_inputs", return_value=data),
                  patch.object(cohort.sl, "plan", return_value=(self.parts, self.report)),
                  patch.object(cohort, "MEMBERS_SHA", cohort.sha(cohort.canonical(items))),
                  patch.object(cohort, "CANDIDATES_SHA", cohort.sha(self.payload)),
                  patch.object(cohort, "INCOMPLETE", ()),
                  patch.object(cohort, "COHORT_SHA", cohort.sha(self.payload))):
            p.start()
            self.addCleanup(p.stop)

    def rejects(self):
        with self.assertRaises(ValueError):
            cohort.stage(*self.args)
        self.assertFalse(self.output.exists())

    def test_canonical_order_aliases_filter_dedup_and_exclusive_output(self):
        report = cohort.stage(*self.args)
        self.assertEqual(report, dict(checked=6, entries=3, frames=36,
                                      partitions={"train": 2, "tuning": 1}))
        self.assertEqual(self.output.stat().st_mode & 0o777, 0o600)
        self.assertEqual(self.output.read_bytes(), self.payload)
        with self.assertRaises(ValueError):
            cohort.stage(*self.args)
        self.assertEqual(self.output.read_bytes(), self.payload)

    def test_missing_duplicate_candidate_or_unexpected_holdout(self):
        extra = self.videos / "00001.mp4"
        extra.touch()
        self.rejects()
        extra.unlink()
        (self.videos / "00006.mp4").unlink()
        self.rejects()

    def test_quarantine_only_pinned_train_offsets(self):
        with patch.object(cohort, "CANDIDATES_SHA", "changed"):
            self.rejects()
        with patch.object(cohort, "INCOMPLETE", (1,)):
            self.rejects()
        rows = json.loads(self.payload)[1:]
        with patch.object(cohort, "INCOMPLETE", (0,)), patch.object(
                cohort, "COHORT_SHA", cohort.sha(cohort.canonical(rows))):
            self.assertEqual(cohort.stage(*self.args)["entries"], 2)

    def test_partition_leak_or_split_drift(self):
        self.parts[4] = "tuning"
        self.rejects()
        self.parts[4] = "train"
        self.report["annotation_order_split_sha256"] = "changed"
        self.rejects()

    def test_metadata_video_or_final_digest_drift(self):
        with patch.object(cohort, "COHORT_SHA", "changed"):
            self.rejects()
        path = self.videos / "00000.mp4"
        path.write_bytes(b"FIRST")
        self.rejects()
        path.write_bytes(b"first")
        self.members.write_text("[]")
        self.rejects()

    def test_same_content_conflicting_labels(self):
        item = ({"user_id": "actor", "length": "1"}, "train", "group")
        signature = (1, f"{zlib.crc32(b'x'):08x}")
        videos = self.output.parent / "pair"
        videos.mkdir()
        pair = {n: (*item, n, signature) for n in ("00000", "00001")}
        for n in pair:
            (videos / (n + ".mp4")).write_bytes(b"x")
        with self.assertRaises(ValueError):
            cohort.verify(pair, videos)

    def test_archive_reads_only_development_payloads(self):
        from zipfile import ZipFile
        from stage_archive import unpack
        archive = self.output.parent / "input.zip"
        root = self.output.parent / "staged"
        with ZipFile(archive, "w") as z:
            for n in range(7):
                raw = b"hidden" if n == 1 else (self.videos / f"{n:05d}.mp4").read_bytes()
                z.writestr(f"train/{n}.mp4", raw)
        read = ZipFile.read

        def guard(instance, member):
            self.assertNotEqual(member, "train/1.mp4")
            return read(instance, member)

        with patch.object(ZipFile, "read", guard):
            report = unpack(*self.args[:3], archive, root)
        self.assertEqual(report["entries"], 3)
        self.assertFalse((root / "video/00001.mp4").exists())
        self.assertEqual((root / "entries.json").read_bytes(), self.payload)
        with self.assertRaises(FileExistsError):
            unpack(*self.args[:3], archive, root)

    def test_reject_links_and_git(self):
        self.output.symlink_to(self.output.parent / "absent")
        self.rejects()
        self.output.unlink()
        git = self.output.parent / ".git"
        git.touch()
        self.rejects()
        git.unlink()
        path = self.videos / "00004.mp4"
        path.unlink()
        path.symlink_to(self.videos / "00003.mp4")
        self.rejects()

    def test_sanitized_cli(self):
        stderr = io.StringIO()
        private = "secret-fixture"
        with contextlib.redirect_stderr(stderr), self.assertRaises(SystemExit):
            cohort.main([private] * 5 + [str(self.output)])
        self.assertNotIn(private, stderr.getvalue())
        self.assertNotIn(str(self.output), stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
