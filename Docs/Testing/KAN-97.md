# KAN-97 · Swift Package Manager migration

[BUILD-01](https://tverpokhdeb.atlassian.net/browse/KAN-97) · [NFR-06 and NFR-13](../Requirements/NonFunctional.md) · [Current build instructions](../ContinuousIntegration.md#run-locally)

## AC1 · Resolve the app from a clean checkout

Open `ASLearner.xcodeproj` and use the shared ASLearner scheme. The first resolution needs network access. A local binary download, Ruby setup and an external workspace are no longer prerequisites.

| Dependency | Authority | How the app consumes it |
| --- | --- | --- |
| SwiftUIPager 2.5.0 | [Project lockfile](../../ASLearner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved) | Existing SwiftUI package product |
| MediaPipe 1.4.0 | [Official Swift package](https://github.com/google-ai-edge/mediapipe/blob/v1.4.0/Package.swift) and the project lockfile | MediaPipeTasksVision supplies its common binary and linker settings. The options value is mutable in the [gesture adapter](../../ASLearner/Services/GestureRecognition/MediaPipeGestureRecognitionService.swift). |
| llama.cpp b6000 | [LlamaRuntime manifest](../../Packages/LlamaRuntime/Package.swift) | The binary target uses the same upstream archive and SHA-256 as the earlier manual download. |
| LearningDomain and InformationScreens | [ASLearnerKit](../../Packages/ASLearnerKit/Package.swift) | These two libraries remain independent of the ML packages. |

**Passed locally.** Exported the staged tree to a new directory. It contained no Pods, Podfile, loose llama framework, external workspace or GGUF weights. Resolved with `-onlyUsePackageVersionsFromResolvedFile` into fresh Derived Data. The lockfile was unchanged. The package manager may reuse cached downloads.

## AC2 · Build, embed and test

**Passed locally.** Xcode 27.2 built an unsigned Release for iOS and ran 24 hosted tests in Debug on an iPhone 17 simulator with iOS 26.5. No failures or skips. The Release app embedded MediaPipeTasksCommon, MediaPipeTasksVision and llama. The executable had no Pods linkage. The bundled gesture model matched the tracked bytes.

[AppBundleTests](../../ASLearnerTests/AppBundleTests.swift) opened the real recognition session and processed two synthetic 128 × 128 BGRA frames at 1000 and 1033 ms. Each produced a non-nil no-detection result. This guards against silent adapter errors. It does not measure sign accuracy, camera behaviour on hardware or text generation with local weights.

## AC3 · Automation and recovery

**Passed in a Git checkout.** The sandboxed version phase needs recursive access to its declared `.git` input in both app configurations. With `USE_RECURSIVE_SCRIPT_INPUTS_IN_SCRIPT_PHASES` enabled, the Release and Debug bundles both reported `CFBundleShortVersionString` 0.0.3 and `CFBundleVersion` 12 from `v0.0.3-rc.4`. A source archive without Git history exercises the [fallback](../Versioning.md) instead.

The [PR workflow](../../.github/workflows/ios.yml) tests the two ASLearnerKit libraries before resolving the app. The package step passed locally with seven domain and three presentation tests. The [baseline script](../../Tools/Baseline/check.py) reported each missing input in separate fixtures for the lockfile, binary manifest and gesture model.

To roll back the dependency change, revert the migration as a unit. The previous [integration revision](https://github.com/WoTRemboy/ASLearner/commit/009a7fadbebb0423644818e98024686f6334421b) uses the [historical setup](KAN-12.md). Reopen its external workspace only after restoring the previous dependency inputs. This migration changes no learner data.
