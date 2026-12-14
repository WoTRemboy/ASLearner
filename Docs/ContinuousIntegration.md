# Pull request checks

Open a pull request against `test` for integration. The same checks apply to an authorised promotion from `test` into `main`. The [release hold](Versioning.md#release-checklist) stays active until explicitly lifted.

GitHub runs both checks on the proposed merge when a PR opens, reopens or receives new commits. Drafts and documentation changes are included. A new commit cancels the previous iOS run for that PR.

| Required GitHub Actions check | What it verifies |
| --- | --- |
| [Build and test iOS](../.github/workflows/ios.yml) | Verification of all twelve first-party dependencies, isolated builds of the non-UI libraries and every test target declared by the ASLearnerKit manifest before installing app dependencies, an unsigned Release build for generic iOS, a Debug build for iPhone Simulator and hosted Swift Testing suites in the shared ASLearner scheme |
| [Check version policy](../.github/workflows/version.yml) | The versioning tests and a read-only preview of the merged version, including the promotion rules for `main` |

[Publish version](../.github/workflows/publish-version.yml) runs separately on a push to `test` or `main`. Its jobs belong to the push and never run as PR checks. A merge into `test` can trigger both publication and a preview for an open PR into `main`.

The iOS job uses macOS 26. SwiftPM resolves the [locked packages](../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) and verifies the [llama.cpp b6000 archive](../Packages/LlamaRuntime/Package.swift) by SHA-256. The app imports the official [MediaPipeTasksVision product](https://github.com/google-ai-edge/mediapipe/blob/v1.4.0/Package.swift). The PR checks need no signing certificates, camera access or GGUF weights.

When an open promotion PR receives a new `test` commit, the version preview may start before candidate publication. It polls for a tag on that exact commit for up to 90 seconds, then applies the same version validation. If publication takes longer, verify its result and re-run the failed version check.

## Run locally

Open `ASLearner.xcodeproj` and select the shared ASLearner scheme. Use Xcode with Swift 6.2 or later, an iOS 26 SDK or newer and an iPhone simulator on Apple silicon. SwiftPM downloads SwiftUIPager 2.5.0, MediaPipe 1.4.0 and llama.cpp b6000 on first resolution. The gesture model remains an app resource. Check the project lockfile into Git whenever a package revision changes.

From the repository root run `python3 -B Tools/Baseline/check.py` for the app builds and hosted tests. It selects an installed iOS 26 runtime even when a newer major version is available. The [KAN-12 setup](Testing/KAN-12.md) describes the historical build. To reproduce both package and host checks, use the following commands.

```sh
python3 -B Tools/Architecture/check.py
(cd Packages/ASLearnerKit && swift build --target LearningDomain && \
  swift build --target LearningProgress && \
  swift build --target QuizGeneration && \
  xcodebuild -scheme ASLearnerKit-Package \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO test)
xcodebuild -resolvePackageDependencies -project ASLearner.xcodeproj \
  -scheme ASLearner -onlyUsePackageVersionsFromResolvedFile
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner \
  -disableAutomaticPackageResolution -configuration Release \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ASLearner.xcodeproj -scheme ASLearner \
  -disableAutomaticPackageResolution -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=latest' \
  -parallel-testing-enabled NO test
python3 -B -m unittest discover -s .github/scripts -v
```

To run just the app tests, open `ASLearner.xcodeproj`, select the ASLearner scheme and an iPhone simulator, then press Command-U. Add new tests under [ASLearnerTests](../ASLearnerTests). The app owns the MediaPipe package product. Hosted tests use the installed app and model.

The suites cover lesson progression, recognition result mapping, processing synthetic frames and resources in the installed app. They do not measure sign language accuracy or test a live camera. The Release build checks compilation and linking. Device testing and distribution signing remain separate.

## Diagnose a failure

Open the failed check from the PR. Inspect the first failing step. A successful Swift test command must also report at least one passing test, zero failures and zero skips in `Tests.xcresult`. If Xcode produced a result bundle before a failure, download the diagnostics artifact within seven days and open the extracted `.xcresult` in Xcode.

Keep the job names in sync with both branch rulesets. When renaming a check, run the replacement on a PR and update the required checks before retiring the old name. Only a successful merge triggers version publication.
