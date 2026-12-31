"""Temporarily make only a new QA practice directory read-only during a UI check."""

import argparse
import json
import os
from pathlib import Path
import stat
import subprocess
import time
import uuid


def simctl(*args):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True).strip()


def practice_directory(sim):
    devices = json.loads(simctl("list", "devices", "available", "--json"))["devices"]
    matches = [device for group in devices.values() for device in group if device["udid"] == sim]
    if (len(matches) != 1 or matches[0]["state"] != "Booted"
            or not matches[0]["name"].startswith("KAN-122 M12 QA ")):
        raise ValueError("Use a dedicated, booted KAN-122 M12 QA simulator.")
    bundle = "com.wotremb.ASLearner"
    app = Path(simctl("get_app_container", sim, bundle, "app"))
    if not (app / "MayaPractice.json").is_file():
        raise ValueError("Install the Signa 1.12 simulator product first.")
    home = Path(simctl("get_app_container", sim, bundle, "data")).resolve(strict=True)
    folder = home / "Library/Application Support/MayaPractice"
    if sim not in home.parts or folder.resolve() != folder:
        raise ValueError("Unexpected container or redirected folder.")
    if folder.exists() and any(folder.iterdir()):
        raise ValueError("Use a fresh QA profile with no practice data.")
    return folder


def prepare_recall(folder, attachments):
    """Use only the synthetic two-lesson evidence emitted by the matching host XCTest."""
    directory = attachments.resolve(strict=True)
    manifest = json.loads((directory / "manifest.json").read_bytes())
    rows = [a for t in manifest if t["testIdentifier"].startswith("MayaAssistanceTests/")
            for a in t["attachments"] if not a["isAssociatedWithFailure"]
            and a["suggestedHumanReadableName"].startswith("SyntheticMayaRecall_")]
    if len(rows) != 1:
        raise ValueError("Expected one synthetic recall attachment.")
    source = (directory / rows[0]["exportedFileName"]).resolve(strict=True)
    if source.parent != directory or source.suffix != ".json" or source.stat().st_size > 81920:
        raise ValueError("Unexpected attachment path or size.")
    data = source.read_bytes()
    if json.loads(data)["version"] != 9:
        raise ValueError("Unexpected practice version.")
    folder.mkdir(exist_ok=True, parents=True)
    with (folder / "Schedule.json").open("xb") as dest:
        dest.write(data)


def run(sim, results, recall=None, discard=False):
    folder = practice_directory(sim)
    results.mkdir(exist_ok=False)
    condition = "MAYA_SAVE_DISCARD" if discard else "MAYA_SAVE_CONFLICT"
    if recall:
        prepare_recall(folder, recall)
        condition = "MAYA_RECALL_SAVE"
    command = [
        "xcodebuild", "test", "-project", "MayaHostChecks.xcodeproj", "-scheme", "MayaHostChecks",
        "-destination", "platform=iOS Simulator,id=" + sim, "-parallel-testing-enabled", "NO",
        "-collect-test-diagnostics", "never", "-derivedDataPath", str(results / "Derived"),
        "-resultBundlePath", str(results / "Conflict.xcresult"),
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS=" + condition,
        "PRODUCT_BUNDLE_IDENTIFIER=com.wotremb.MayaHostChecks." + condition.replace("_", ""),
    ]
    denied = restored = False
    log = results / "Conflict.log"
    with log.open("x") as output, subprocess.Popen(
        command, cwd=Path(__file__).resolve().parent, stdout=output, stderr=subprocess.STDOUT
    ) as process:
        fd = None
        try:
            # Only the synthetic snapshot or the UI opt-in can create this file.
            deadline = time.monotonic() + 240
            while process.poll() is None:
                if time.monotonic() >= deadline:
                    raise TimeoutError("The UI runner did not reach the recovery screen in time.")
                if not denied and (folder / "Schedule.json").is_file():
                    if folder.resolve() != folder or (folder / "Schedule.json").is_symlink():
                        raise ValueError("Unexpected practice path.")
                    fd = os.open(folder, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
                    mode = stat.S_IMODE(os.fstat(fd).st_mode)
                    denied = True
                    os.fchmod(fd, mode & ~0o222)
                if denied and "Added attachment named 'H09Write'" in log.read_text(errors="replace"):
                    os.fchmod(fd, mode)
                    restored = True
                    break
                time.sleep(0.05)
            code = process.wait(timeout=180)
        finally:
            if fd is not None:
                try:
                    if denied and not restored:
                        os.fchmod(fd, mode)
                finally:
                    os.close(fd)
            if process.poll() is None:
                process.terminate()
    # Retry and discard share a test name. Reject a cached plug-in for a different scenario.
    report = log.read_text(errors="replace")
    expected = "SavedRecall" if recall else "SaveProfile"
    recovered = "Added attachment named 'H09Recovered'" in report
    scenario_matches = (
        f"Added attachment named '{expected}'" in report
        and recovered == (recall is None and not discard)
    )
    if code or not restored or not scenario_matches or (folder / "Schedule.json").exists():
        raise RuntimeError(f"Check the isolated runner log at {log}")
    print("The round was deliberately discarded." if discard else "The same result was saved on retry.")
    print("The synthetic practice profile was erased.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("simulator", type=uuid.UUID)
    parser.add_argument("results", type=Path)
    scenario = parser.add_mutually_exclusive_group()
    scenario.add_argument("--recall-from", type=Path, help="Directory of exported host XCTest attachments")
    scenario.add_argument("--discard", action="store_true", help="Confirm discard and check that coverage stays zero")
    args = parser.parse_args()
    run(str(args.simulator).upper(), args.results.resolve(), args.recall_from, args.discard)
