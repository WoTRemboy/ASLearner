"""Check a built ASLearner.app, including cached products predating the 1.12 update."""

import argparse
from pathlib import Path
import plistlib

import materials


def verify(app):
    info = plistlib.loads(materials.read(app, "Info.plist"))
    if (info.get("CFBundleIdentifier") != "com.wotremb.ASLearner"
            or info.get("CFBundleExecutable") != "ASLearner"
            or info.get("CFBundleSupportedPlatforms") not in (["iPhoneSimulator"], ["iPhoneOS"])):
        raise ValueError("Expected an ASLearner iOS application.")

    # Both simulator and device products now contain the same learner resources.
    # A previous opt-in build may have left the editor bundle in the output directory.
    allowed = materials.MOVIES | set(materials.PINS)
    for item in app.rglob("*"):
        if (item.name.startswith("MayaPractice") or item.suffix.lower() in {".json", ".mp4", ".mov"}
                or item.name in {"Joint.csv", "Credits.md", materials.LICENCE, materials.CREDITS}):
            if item.relative_to(app).as_posix() not in allowed:
                raise ValueError(f"Unexpected bundled material {item.name}")
    materials.verify(app, app)

    # Xcode can place Debug code in a separate image. Inspect both layouts.
    images = materials.read(app, "ASLearner")
    debug = app / "ASLearner.debug.dylib"
    if debug.exists() or debug.is_symlink():
        images += materials.read(app, debug.name)
    # Short Swift literals such as "maya.map" can be encoded directly into Release
    # instructions. Verify type metadata and long strings here. XCUITest taps the controls.
    for marker in ("MayaRoadmapMenu", "MayaProfileEntry", "MayaPracticeHost", "PracticeMemory",
                   "MayaLessonMap", "LessonMapOverview", "LessonMapDetail", "maya.preferences",
                   "MayaPractice-%02d-%02d.mp4", materials.CATALOGUE):
        if marker.encode() not in images:
            raise ValueError(f"Missing learner code marker {marker}")
    for marker in ("--editor-check", "--practice-preview-", "--editor-preview-", "--daily-qa-",
                   "EditorDesk", "EditorPage", "EditorSession", "Editor.json",
                   "MayaPractice111.bundle", "Joint.csv", "editor.option."):
        if marker.encode() in images:
            raise ValueError(f"Unexpected editor or preview code marker {marker}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    args = parser.parse_args()
    try:
        verify(args.app)
    except (ValueError, OSError, KeyError, plistlib.InvalidFileException) as error:
        parser.exit(1, f"error: {error}\n")
    print("Verified offline Maya practice resources and executable markers in ASLearner.")
