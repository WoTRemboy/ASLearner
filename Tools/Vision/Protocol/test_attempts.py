"""Synthetic edge cases for the proposed continuous evaluation protocol."""
import json
import unittest
from pathlib import Path

from attempts import score


def call(at, label="A"):
    return {"at": at, "label": label}


class ProtocolTests(unittest.TestCase):
    def setUp(self):
        self.fixture = json.loads(Path(__file__).with_name("fictional.json").read_text())
        self.session = self.fixture["session"]
        self.windows = self.session["windows"]

    def classify(self, *events):
        return score(self.session, list(events), 600)

    def test_example(self):
        report = score(**self.fixture)
        full = report["attempts"]["full"]
        self.assertEqual((full["windows"], full["clean"], full["wrong_id"], full["extra"]), (2, 1, 1, 1))
        self.assertEqual(report["attempts"]["short"]["censored"], 1)
        self.assertEqual(report["controls"]["aborted"]["calls"], 1)
        self.assertEqual(report["rest_calls_per_minute"], 2)
        self.assertEqual(report["full_hit_delay_ms"], {"p50": [120, 200], "p95": [120, 200]})

    def test_uncertain_and_inclusive_boundaries(self):
        for at, expected in [(100, "ambiguous_onset"), (139, "ambiguous_onset"),
                             (140, "early"), (899, "early"), (900, "ambiguous_end_or_delay"),
                             (979, "ambiguous_end_or_delay"), (980, "timely"), (1500, "timely"),
                             (1501, "ambiguous_end_or_delay"), (1580, "ambiguous_end_or_delay"),
                             (1581, "late")]:
            with self.subTest(at=at):
                full = self.classify(call(at))["attempts"]["full"]
                self.assertEqual(full[expected], 1)
                self.assertEqual(full.get("hit", 0), int(expected == "timely"))
        wide = score(self.session, [call(970)], 50)
        self.assertNotIn("hit", wide["attempts"]["full"])

    def test_first_event_is_final_and_wrong_identity_is_separate(self):
        for initial in (call(899), call(1000, "B"), call(1100, "B")):
            full = self.classify(initial, call(1100))["attempts"]["full"]
            self.assertEqual(full["extra"], 1)
            self.assertEqual(full["wrong_id"], int(initial["label"] == "B"))
            self.assertNotIn("hit", full)
        full = self.classify(call(1100), call(1200))["attempts"]["full"]
        self.assertEqual((full["hit"], full["clean"], full["extra"]), (1, 0, 1))

    def test_censoring_never_removes_a_pair(self):
        silent = self.classify()
        self.assertEqual(silent["attempts"]["full"]["miss"], 2)
        self.assertEqual(silent["attempts"]["short"]["censored"], 1)
        self.assertEqual(silent["pairs"]["different"], {"windows": 1, "both_clean": 0})
        self.assertIsNone(silent["full_hit_delay_ms"]["p95"])
        report = self.classify(call(2450), call(3450, "B"))
        self.assertEqual(report["pairs"]["different"]["both_clean"], 1)
        self.windows[3]["label"] = "A"
        self.assertEqual(self.classify(call(2450), call(3450))["pairs"]["same"]["both_clean"], 1)
        self.assertEqual(self.classify(call(2450), call(2500), call(3450))["pairs"]["same"]["both_clean"], 0)

    def test_next_onset_owns_the_boundary_and_truncates_prior_silence(self):
        self.windows[2]["start"] = 1580
        counts = self.classify(call(1580))["attempts"]["short"]
        self.assertEqual((counts["windows"], counts["censored"], counts["ambiguous_onset"]), (2, 1, 1))
        self.windows[2]["start"] += 1
        full = self.classify(call(1580))["attempts"]["full"]
        self.assertEqual(full["ambiguous_end_or_delay"], 1)

    def test_touching_and_uncertain_pair_boundaries_preserve_the_denominator(self):
        self.session["pairs"] = [1]
        for start in (950, 980):
            self.windows[2].update(start=start, onset_latest=start + 20)
            result = self.classify(call(start))
            self.assertEqual(result["pairs"]["same"], {"windows": 1, "both_clean": 0})
            self.assertEqual(result["attempts"]["short"]["censored"], 1)
            self.assertEqual(result["attempts"]["short"]["ambiguous_onset"], 1)
        self.windows[2].update(start=890, onset_latest=899)
        with self.assertRaises(ValueError):
            self.classify()
        self.windows[2].update(start=950, onset_latest=960)
        self.session["pairs"] = []
        with self.assertRaises(ValueError):
            self.classify()

    def test_no_sign_minutes_are_not_all_controls(self):
        self.session.update(windows=[{"kind": "rest", "start": i * 30000} for i in range(4)],
                            pairs=[], stop=120000)
        report = self.classify(call(30000), call(30001))
        self.assertEqual(report["controls"]["rest"]["affected"], 1)
        self.assertEqual(report["rest_calls_per_minute"], 1)
        for row in self.session["windows"]:
            row["kind"] = "unresolved"
        self.assertIsNone(self.classify()["rest_calls_per_minute"])

    def test_abstentions_are_never_ids(self):
        for label in ("incomplete", "unrecognized", "insufficient", " incomplete "):
            for at in (1100, 9000):
                with self.assertRaises(ValueError):
                    self.classify(call(at, label))
            with self.assertRaises(ValueError):
                windows = list(self.windows)
                windows[1] = dict(windows[1], label=label)
                score(dict(self.session, windows=windows), [], 600)

    def test_reject_noncausal_or_ill_defined_input(self):
        for events in ([call(1), call(0)], [call(36000)], [call(True)], [call(1100, "")]):
            with self.assertRaises(ValueError):
                self.classify(*events)
        for pairs in ([1, 2], [-1], [0], [3], [2, 2], [False]):
            with self.assertRaises(ValueError):
                score(dict(self.session, pairs=pairs), [], 600)
        for field, bad in (("end_max", 1700), ("onset_latest", 920), ("end_min", 990), ("start", 0)):
            with self.assertRaises(ValueError):
                score(dict(self.session, windows=[self.windows[0], dict(self.windows[1], **{field: bad})],
                           pairs=[], stop=1700), [], 600)
