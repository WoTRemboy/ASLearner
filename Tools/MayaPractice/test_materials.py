"""Run with python3 -B -m unittest discover -s Tools/MayaPractice. No local export is needed."""

from pathlib import Path
import plistlib
import re
from tempfile import TemporaryDirectory
from unittest import TestCase, mock

import materials
import verify_product


class MaterialTests(TestCase):
    def test_tracked_resources_and_runtime_pins(self):
        catalogue, records = materials.verify()
        self.assertEqual(len(set(records)), 50)
        self.assertEqual(len({lesson["id"] for lesson in catalogue["lessons"]}), 10)
        self.assertEqual(len({sign["sha256"] for lesson in catalogue["lessons"] for sign in lesson["signs"]}), 50)
        pin, = (materials.ROOT / "ASLearner/Features/Maya").rglob("PracticeContentPin.swift")
        swift = pin.read_text()
        # The schedule stays in the 1.11 namespace despite the new catalogue digest.
        for key, digest in [
            ("profile", materials.PROFILE_PIN),
            ("catalogue", materials.PINS[materials.CATALOGUE]),
            ("credits", materials.PINS[materials.CREDITS]),
            ("licence", materials.PINS[materials.LICENCE]),
        ]:
            self.assertIn(f'static let {key} = "{digest}"', swift)

    def test_register_preserves_credited_sources_and_matches_current_cues(self):
        catalogue, records = materials.verify()
        signs = [sign for lesson in catalogue["lessons"] for sign in lesson["signs"]]
        lines = (materials.ROOT / "Docs/Content/SlovoRegister.md").read_text().splitlines()
        rows = [line for line in lines if line.startswith("| `slovo-")]
        self.assertEqual(len(rows), 50)
        original = "https://github.com/WoTRemboy/ASLearner/blob/e915a16042ebe9df86f5b5ec5fe90a63213fb9bf"
        for number, (row, (label, take, _), sign) in enumerate(zip(rows, records, signs), 9):
            sign_id = "slovo-" + take.split("-")[0]
            gif = f"../../ASLearner/Resources/Maya/{take}.gif"
            source = f"{original}/ASLearner/Resources/Maya/MayaCredits.txt#L{number}"
            self.assertEqual(row, f"| `{sign_id}` | {label.capitalize()} | [{take}]({gif}) · [source]({source}) "
                                  f"| {sign['cue']} | Unknown | Pending | None |")

    def test_learner_only_schema_and_neutral_prompts(self):
        catalogue, _ = materials.verify()
        self.assertEqual(set(catalogue), {"format", "lessons", "prompts"})
        self.assertEqual(catalogue["format"], 1)
        for lesson in catalogue["lessons"]:
            self.assertEqual(set(lesson) - {"prompts"}, {"id", "title", "practice", "signs"})
            prompts = lesson.get("prompts", catalogue["prompts"])
            self.assertEqual(len(set(prompts)), 3)
            words = set(re.findall(r"\w+", " ".join(prompts).casefold()))
            for sign in lesson["signs"]:
                self.assertEqual(set(sign), {"label", "cue", "sha256"})
                self.assertNotIn(sign["label"].rstrip("!?").casefold(), words)
                self.assertTrue(sign["cue"].strip())
            practice = lesson["practice"]
            self.assertEqual(set(practice), {"album", "contrasts", "descriptions", "notices",
                                             "observation", "sequence"})
            self.assertEqual(len(practice["notices"]), 5)
            self.assertTrue(all(len(set(notice)) == 4 for notice in practice["notices"]))
            self.assertEqual(len(set(practice["descriptions"])), 5)
            self.assertEqual(len(set(practice["sequence"])), 3)
            self.assertEqual([page["target"] for page in practice["album"]], [2, 4, 0])
            for page in practice["album"]:
                self.assertEqual(set(page), {"target", "line"})
            for contrast in practice["contrasts"]:
                self.assertEqual(set(contrast), {"members", "cue"})
                first, second = contrast["members"]
                self.assertTrue(0 <= first < second < 5)

    def test_changed_resource_fails_closed(self):
        original = materials.read
        for name in [*materials.PINS, "MayaPractice-10-05.mp4", "901-a.gif"]:
            with self.subTest(name=name):
                def changed(root, key):
                    return b"changed" if key == name else original(root, key)

                with mock.patch.object(materials, "read", changed), self.assertRaisesRegex(ValueError, name):
                    materials.verify()

    def test_missing_or_linked_resource_fails_closed(self):
        with TemporaryDirectory() as directory:
            base = Path(directory)
            with self.assertRaises(ValueError):
                materials.read(base, "missing")
            (base / "linked").symlink_to(materials.STUDY / materials.CREDITS)
            with self.assertRaises(ValueError):
                materials.read(base, "linked")


class ProductTests(TestCase):
    image = (b"MayaRoadmapMenu MayaProfileEntry MayaPracticeHost PracticeMemory MayaLessonMap "
             b"LessonMapOverview LessonMapDetail maya.preferences MayaPractice-%02d-%02d.mp4 MayaPractice.json")

    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.app = Path(temp.name)
        self.main = self.app / "ASLearner"
        self.debug = self.app / "ASLearner.debug.dylib"
        self.main.write_bytes(self.image)
        self.platform("iPhoneOS")
        # MaterialTests checks real bytes. Only simulate the build layout and executable here.
        patcher = mock.patch.object(materials, "verify")
        self.check_assets = patcher.start()
        self.addCleanup(patcher.stop)

    def platform(self, name):
        (self.app / "Info.plist").write_bytes(plistlib.dumps({
            "CFBundleIdentifier": "com.wotremb.ASLearner",
            "CFBundleExecutable": "ASLearner",
            "CFBundleSupportedPlatforms": [name],
        }))

    def test_device_and_simulator_check_the_same_flat_resources(self):
        verify_product.verify(self.app)
        self.check_assets.assert_called_once_with(self.app, self.app)
        self.platform("iPhoneSimulator")
        self.main.write_bytes(b"stub")
        self.debug.write_bytes(self.image)
        verify_product.verify(self.app)
        self.assertEqual(self.check_assets.call_count, 2)

    def test_no_editor_profile_or_other_recordings_in_product(self):
        for name in ["MayaPractice111.bundle", "Editor.json", "Schedule.json", "Joint.csv",
                     "Credits.md", "01.mp4", "original.MP4", "clip.mov"]:
            with self.subTest(name=name):
                extra = self.app / name
                extra.touch()
                with self.assertRaisesRegex(ValueError, "Unexpected bundled material"):
                    verify_product.verify(self.app)
                extra.unlink()

    def test_missing_learner_and_retained_editor_code_fail(self):
        for marker in [b"MayaLessonMap", b"LessonMapDetail", b"MayaProfileEntry", b"MayaRoadmapMenu"]:
            with self.subTest(marker=marker):
                self.main.write_bytes(self.image.replace(marker, b""))
                with self.assertRaisesRegex(ValueError, marker.decode()):
                    verify_product.verify(self.app)
        self.main.write_bytes(self.image)
        for marker in [b"EditorDesk", b"EditorSession", b"EditorPage", b"--editor-preview-", b"--daily-qa-"]:
            with self.subTest(marker=marker):
                self.debug.write_bytes(marker)
                with self.assertRaisesRegex(ValueError, "Unexpected editor"):
                    verify_product.verify(self.app)
