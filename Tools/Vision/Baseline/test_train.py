"""Synthetic end-to-end checks for the private KAN-101 loader and checkpoint writer."""

import tempfile
import unittest
from pathlib import Path

import train
from baseline import assignments, trajectory


class TrainingTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.data = self.root / "data"
        self.data.mkdir(mode=0o700)
        self.records = []
        for row in (assignments()[0], assignments()[-1]):
            payload = trajectory(row, train.SPLIT)
            self.records.append(dict(sha256=row.source, frames=len(payload["timeline"]["samples"]),
                                     partition=row.part, signer=row.signer, group=row.signer,
                                     label=row.label))
            (self.data / (row.source + ".json")).write_bytes(train.encode(payload))
        self.raw = train.encode(self.records)
        self.pin = train.digest(self.raw)
        self.rows = train.load_rows(self.raw, self.pin)
        self.source = self.path(0)
        self.marker = self.data / "COMPLETE"
        lines = [self.pin, train.SPLIT] + sorted(
            r["sha256"] + " " + train.digest(self.path(i).read_bytes())
            for i, r in enumerate(self.records))
        self.marker.write_text(train.digest("\n".join(lines).encode()))

    def path(self, i):
        return self.data / (self.records[i]["sha256"] + ".json")

    def test_pin_group_reuse_and_test_rejected(self):
        with self.assertRaises(ValueError):
            train.load_rows(self.raw, "other")
        for key, value in (("partition", "test"), ("group", self.records[0]["group"]),
                           ("signer", self.records[0]["signer"])):
            raw = train.encode([self.records[0], {**self.records[1], key: value}])
            with self.assertRaises(ValueError):
                train.load_rows(raw, train.digest(raw))

    def test_exact_inventory_and_marker(self):
        extra = self.data / "extra"
        extra.touch()
        with self.assertRaises(ValueError):
            train.verify(self.data, self.rows, self.pin)
        extra.unlink()
        self.marker.write_text("0" * 64)
        with self.assertRaises(ValueError):
            train.verify(self.data, self.rows, self.pin)
        self.marker.unlink()
        with self.assertRaises(ValueError):
            train.verify(self.data, self.rows, self.pin)

    def test_isolated_workers_join_in_manifest_order(self):
        from extract import assemble
        parts = self.root / "parts"
        parts.mkdir()
        for i in range(2):
            child = parts / str(i)
            child.mkdir(mode=0o700)
            self.path(i).rename(child / self.path(i).name)
        self.marker.unlink()
        from unittest.mock import patch
        with patch("extract.COHORT", self.pin):
            assemble(parts, self.data, self.rows, 2)
        hashes, _ = train.verify(self.data, self.rows, self.pin)
        self.assertEqual(2, len(hashes))

    def test_wrong_worker_or_wrong_timeline_never_completes(self):
        from extract import assemble
        parts = self.root / "parts"
        child = parts / "0"
        child.mkdir(mode=0o700, parents=True)
        self.marker.unlink()
        self.path(1).rename(child / self.path(1).name)
        with self.assertRaises(ValueError):
            assemble(parts, self.data, self.rows, 2)
        self.assertFalse(self.marker.exists())
        self.path(0).rename(child / self.path(0).name)
        (child / self.path(0).name).write_bytes(b"{}")
        with self.assertRaises(KeyError):
            assemble(parts, self.data, self.rows, 1)
        self.assertFalse(self.marker.exists())

    def test_recheck_payload_before_decode(self):
        hashes, _ = train.verify(self.data, self.rows, self.pin)
        self.assertEqual(2, len(list(train.samples(self.data, self.rows, hashes))))
        self.rows[0][0]["frames"] += 1
        with self.assertRaises(ValueError):
            list(train.samples(self.data, self.rows, hashes))
        self.rows[0][0]["frames"] -= 1
        self.source.write_bytes(self.source.read_bytes() + b" ")
        with self.assertRaises(ValueError):
            list(train.samples(self.data, self.rows, hashes))
        with self.assertRaises(ValueError):
            train.verify(self.data, self.rows, self.pin)

    def test_private_destinations_exclusive_and_bound(self):
        dest = self.root / "checkpoint"
        train.save(dest, {"test": 1}, {})
        self.assertEqual(dest.stat().st_mode & 0o777, 0o700)
        self.assertEqual((dest / "COMPLETE").read_text(), train.digest((dest / "report.json").read_bytes()))
        self.assertIn(train.digest((dest / "checkpoint.json").read_bytes()), (dest / "report.json").read_text())
        with self.assertRaises(FileExistsError):
            train.save(dest, {}, {})
        link = self.root / "link"
        link.symlink_to(self.data)
        with self.assertRaises(ValueError):
            train.local(link)
        (self.root / ".git").touch()
        with self.assertRaises(ValueError):
            train.save(self.data / "new", {}, {})

    def test_sparse_or_matching_signatures(self):
        hand = {i: (.2, .3) for i in range(50)}
        other = {i: (.3, .3) for i in range(50)}
        groups = dict(train=[hand], tuning=[other, {}])
        self.assertEqual(train.screen(groups), dict(pairs=2, sparse=1, flagged=0))
        groups["tuning"].append(hand)
        with self.assertRaises(ValueError):
            train.screen(groups)

    def test_duplicate_distance_threshold_is_inclusive(self):
        left = {i: (0., 0.) for i in range(50)}

        def screen(delta):
            return train.screen(dict(train=[left], tuning=[{i: (delta, delta) for i in left}]))

        for delta in (.004999999, .005):
            with self.assertRaises(ValueError):
                screen(delta)
        self.assertEqual(screen(.005000001)["flagged"], 0)

    def test_duplicate_fields_and_symlinked_sources(self):
        with self.assertRaises(ValueError):
            train.unique([("a", 1), ("a", 2)])
        moved = self.root / "source"
        self.source.rename(moved)
        self.source.symlink_to(moved)
        with self.assertRaises(ValueError):
            train.verify(self.data, self.rows, self.pin)


if __name__ == "__main__":
    unittest.main()
