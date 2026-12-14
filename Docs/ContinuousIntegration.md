# Pull request checks

Open a pull request against `test` for integration. The same checks apply to an authorised promotion from `test` into `main`. The [release hold](Versioning.md#release-checklist) stays active until explicitly lifted.

GitHub runs both checks on the proposed merge when a PR opens, reopens or receives new commits. Drafts and documentation changes are included. A new commit cancels the previous iOS run for that PR.

| Required GitHub Actions check | What it verifies |
| --- | --- |
| [Build and test iOS](../.github/workflows/ios.yml) | An isolated LearningDomain build and both ASLearnerKit test bundles before installing app dependencies, an unsigned Release build for generic iOS, a Debug build for iPhone Simulator and hosted Swift Testing suites in the shared ASLearner scheme |
| [Check version policy](../.github/workflows/version.yml) | The versioning tests and a read-only preview of the merged version, including the promotion rules for `main` |

[Publish version](../.github/workflows/publish-version.yml) runs separately on a push to `test` or `main`. Its jobs belong to the push and never run as PR checks. A merge into `test` can trigger both publication and a preview for an open PR into `main`.

The iOS job runs on [macos-26](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md). It checks out Git history for version resolution, verifies the SHA-256 of the [llama.cpp b6000 archive](https://github.com/ggml-org/llama.cpp/releases/tag/b6000) before extracting it, and uses the committed CocoaPods and Swift Package Manager lockfiles. The PR jobs have read-only repository access. They require no signing certificates, camera access or GGUF weights.

When an open promotion PR receives a new `test` commit, the version preview may start before candidate publication. It polls for a tag on that exact commit for up to 90 seconds, then applies the same version validation. If publication takes longer, verify its result and re-run the failed version check.

## Run locally

For the [KAN-12 baseline](Testing/KAN-12.md), prepare the pinned inputs and run `python3 -B Tools/Baseline/check.py`. It selects an iOS 26 runtime even when a newer major version is installed. The commands below describe the general CI route.

Use Xcode with the iOS 26 SDK or newer, an available iPhone 17 simulator and the CocoaPods version recorded in [Podfile.lock](../Podfile.lock). CI installs that version in a temporary gem directory because deployment mode also checks the tool version. Place the verified `build-apple/llama.xcframework` from the archive at the repository root. The [workflow](../.github/workflows/ios.yml) contains the download URL and digest.

```sh
(cd Packages/ASLearnerKit && swift build --target LearningDomain && \
  xcodebuild -scheme ASLearnerKit-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO test)
pod install --deployment
xcodebuild -resolvePackageDependencies -workspace ASLearner.xcworkspace \
  -scheme ASLearner -onlyUsePackageVersionsFromResolvedFile
xcodebuild -workspace ASLearner.xcworkspace -scheme ASLearner \
  -disableAutomaticPackageResolution -configuration Release \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -workspace ASLearner.xcworkspace -scheme ASLearner \
  -disableAutomaticPackageResolution -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO test
python3 -B -m unittest discover -s .github/scripts -v
```

To run just the app tests, open `ASLearner.xcworkspace`, select the ASLearner scheme and an iPhone simulator, then press Command-U. Add new tests under [ASLearnerTests](../ASLearnerTests). The test bundle uses the host's MediaPipe framework search paths. Linking its static graph library again would register the same calculators twice.

The suites cover lesson progression, recognition result mapping and resources in the installed app. They do not measure sign language accuracy or test a live camera. The Release build checks compilation and linking. Device testing and distribution signing remain separate.

## Diagnose a failure

Open the failed check from the PR. Inspect the first failing step. A successful Swift test command must also report at least one passing test and zero failures in `Tests.xcresult`. If Xcode produced a result bundle before a failure, download the diagnostics artifact within seven days and open the extracted `.xcresult` in Xcode.

Keep the job names in sync with both branch rulesets. When renaming a check, run the replacement on a PR and update the required checks before retiring the old name. Only a successful merge triggers version publication.
