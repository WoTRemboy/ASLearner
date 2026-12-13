# ASLearner changelog

See the [versioning policy](Docs/Versioning.md) for tag formats and the release process.

## Unreleased

- Organise [twelve Codex roles](Docs/Team/START.md) into five teams and independent assurance. Add [local write reservations and versioned handoffs](Docs/Team/Coordination.md) across linked worktrees.
- Share the [product requirements](Docs/Requirements/README.md), [backlog](Docs/Backlog/README.md) and [Swift module migration plan](Docs/MigrationPlan.md) across task branches.
- Separate the read-only version preview on pull requests from tag publication after a merge.
- Require [iOS builds, simulator tests and version checks](Docs/ContinuousIntegration.md) on pull requests into `test` and `main`.
- Resolve the app version and build from local Git tags during normal Xcode builds and display both in Settings.
- Automatically tag merged revisions on `test` and approved promotions on `main`. Export Xcode version and build settings for each tagged commit.
- Add GitHub protection for `main`, `test` and `v*` tags, a pull request template and a versioning guide.

## [0.0.1](https://github.com/WoTRemboy/ASLearner/tree/v0.0.1) · Prototype baseline

Tagged on 13 December 2026 at [ca964cf](https://github.com/WoTRemboy/ASLearner/commit/ca964cfdfb7f0f18fb96b31e5b2db39faabba96e), build 1.

- Record the existing iPhone prototype with lesson navigation, dictionary, camera practice and quizzes.
- This entry identifies the source revision. Device validation, sign assessment accuracy and distribution remain outside this baseline.
