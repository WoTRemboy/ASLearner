"""Build ASLearner and run its hosted tests on an available iOS 26 iPhone."""
import argparse
import json
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def simulator(udid):
    data = json.loads(subprocess.check_output(
        ["xcrun", "simctl", "list", "devices", "available", "-j"], text=True))
    matches = []
    for runtime, devices in data["devices"].items():
        version = runtime.rsplit(".", 1)[-1]
        if not version.startswith("iOS-26-"):
            continue
        for device in devices:
            model = device["deviceTypeIdentifier"].rsplit(".", 1)[-1]
            if not model.startswith("iPhone-"):
                continue
            selected = device["udid"] == udid if udid else model == "iPhone-17"
            if selected:
                matches.append((tuple(map(int, version.split("-")[1:])), device["udid"]))
    if not matches:
        raise SystemExit("No matching iOS 26 iPhone. See xcrun simctl list devices available and --simulator.")
    return max(matches)[1]


def check_dependencies():
    manifest = ROOT / "Pods/Manifest.lock"
    if not manifest.is_file() or manifest.read_bytes() != (ROOT / "Podfile.lock").read_bytes():
        raise SystemExit("Pods are missing or stale. Run pod install --deployment.")
    for path in ("llama.xcframework/Info.plist", "ASLearner/Resources/Models/gesture_recognizer.task"):
        if not (ROOT / path).is_file():
            raise SystemExit(f"Missing {path}. Follow Docs/Testing/KAN-12.md before building.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--simulator", help="iOS 26 iPhone UDID (default: newest installed iOS 26 iPhone 17)")
    parser.add_argument("--derived-data", type=Path, help="Dedicated cache for this checkout")
    args = parser.parse_args()
    check_dependencies()
    target = simulator(args.simulator)
    output = Path(tempfile.mkdtemp(prefix="ASLearner-tests-"))
    print(f"Local build logs and test results: {output}", flush=True)
    derived = args.derived_data.resolve() if args.derived_data else output / "DerivedData"
    common = ["xcodebuild", "-workspace", "ASLearner.xcworkspace", "-scheme", "ASLearner",
              "-derivedDataPath", str(derived)]

    bundle = output / "Tests.xcresult"

    def run(name, *flags):
        command = common + list(flags)
        print(shlex.join(command), flush=True)
        log = output / f"{name}.log"
        with log.open("w") as stream:
            status = subprocess.run(command, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT)
        if name == "test" and bundle.is_dir():
            summary = subprocess.run(
                ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(bundle)],
                text=True, stdout=subprocess.PIPE)
            if summary.returncode == 0:
                (output / "summary.json").write_text(summary.stdout)
        if status.returncode:
            print("".join(log.read_text(errors="replace").splitlines(keepends=True)[-25:]), file=sys.stderr)
            raise SystemExit(f"{name} failed. See {log}")

    run("resolve", "-resolvePackageDependencies", "-onlyUsePackageVersionsFromResolvedFile")
    run("release", "-disableAutomaticPackageResolution", "-configuration", "Release",
        "-destination", "generic/platform=iOS", "CODE_SIGNING_ALLOWED=NO", "build")
    run("test", "-disableAutomaticPackageResolution", "-configuration", "Debug",
        "-destination", f"platform=iOS Simulator,id={target}", "-parallel-testing-enabled", "NO",
        "-resultBundlePath", str(bundle), "test")
    summary = output / "summary.json"
    if not summary.is_file():
        raise SystemExit(f"Could not read test counts from {bundle}")
    result = json.loads(summary.read_text())
    print(f"Passed {result['passedTests']}, failed {result['failedTests']}, skipped {result['skippedTests']}.")
    if not result["passedTests"] or result["failedTests"] or result["skippedTests"]:
        raise SystemExit("Incomplete baseline. Inspect the test result bundle.")


if __name__ == "__main__":
    main()
