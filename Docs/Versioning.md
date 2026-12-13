# ASLearner versioning and branch rules

**Release hold** · Keep `main` unchanged until the owner explicitly authorises a release. All current pull requests target `test`. The default branch on GitHub is still `main`, so select the base explicitly.

## From task to integration

| Branch | Start from | Pull request base | Purpose |
| --- | --- | --- | --- |
| `codex/KAN-12-build-baseline` | Latest `origin/test` | `test` | Example of one Jira task and its subtasks |
| `codex/github-versioning` | Latest `origin/test` | `test` | Example of repository work without a Jira key |
| `codex/release-0.1.0` | Latest `origin/test` | `test` | Example of selecting a new minor series and updating the changelog |
| `test` | Integrated work | `main` only after release approval | Shared integration and candidate testing |
| `main` | Approved promotion of `test` | — | Protected release history |

Use one short-lived branch per change. Include the Jira key when available and use a short English description in kebab case. Use the same route for fixes. One writer owns a checkout at a time. Reusable agent roles do not need permanent branches. The branch examples and version numbers above illustrate the convention.

1. Check `git status --short --branch` and preserve pending work. Fetch the latest `origin/test`. Wait for required dependencies to land before branching from it.
2. Create the topic branch, push only that branch and open a draft PR with base `test`. Include the issue key, acceptance criteria, version impact and checks.
3. Review the diff against the current base. Run the affected checks, record blocked checks and resolve review conversations. When approved for integration, merge into `test`. Delete only the completed topic branch when cleanup is authorised.

Copy the [PR template](../.github/pull_request_template.md) into the description until it reaches the default branch. [GitHub loads templates from the default branch](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/creating-a-pull-request-template-for-your-repository).

## Automatic versioning

[Version preview](../.github/workflows/version.yml) runs only on pull requests to `test` and `main`. Its single required job, **Check version policy**, tests the versioning logic and previews the proposed merge with read-only access.

[Publish version](../.github/workflows/publish-version.yml) runs on [pushes to the protected branches](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#push). It excludes branch creation, deletion and forced updates. **Verify version before tagging** repeats the tests on the exact pushed commit. After it passes, **Tag the merged revision** gets write access to create or reuse the annotated tag and saves `Version.xcconfig`. It never pushes branch commits, opens another PR or publishes a GitHub Release.

Each merge into `test` counts, including documentation and configuration changes. The following sequence starts from the [existing prototype](https://github.com/WoTRemboy/ASLearner/tree/v0.0.1) and illustrates two development cycles.

| Event | Annotated tag | Xcode marketing version | Build |
| --- | --- | --- | ---: |
| Prototype at `ca964cf` | `v0.0.1` | `0.0.1` | 1 |
| First merge into `test` | `v0.0.2-rc.1` | `0.0.2` | 2 |
| Next merge into `test` | `v0.0.2-rc.2` | `0.0.2` | 3 |
| Approved promotion into `main` | `v0.0.2` | `0.0.2` | 4 |
| Next merge into `test` | `v0.0.3-rc.1` | `0.0.3` | 5 |

**Choosing a version.** The default is the next patch after the highest stable tag. Stay on the highest open candidate series and increase its numeric suffix. To start a new minor series, set `MARKETING_VERSION` in both [Xcode configurations](../ASLearner.xcodeproj/project.pbxproj) to a higher numeric version such as `0.1.0` in a reviewed PR to `test`. This starts `v0.1.0-rc.1`. Use a minor increment for new capabilities and breaking changes during initial development. Reserve `1.0.0` for the first owner-approved stable contract. Follow [Semantic Versioning](https://semver.org/) after that.

**Build identity.** The [version script](../.github/scripts/version.py) reads protected annotated tags. The subject of each new tag records its build, for example `ASLearner v0.0.2-rc.1 (build 2)`. A new build is one above the largest recorded build or Xcode default, whichever is higher. Re-running the same commit reuses its exact tag and build. A rebuild for separate distribution needs a new merged revision. The two Xcode configurations must agree.

**Operations.** GitHub [queues publication runs](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency) for both branches together. Never move or delete a version tag. If a push, checkout or upload fails, inspect the run and retry it after correcting the failure. A retry can re-export an existing tag. An older untagged revision cannot supersede a newer candidate. A missing baseline, malformed version metadata or ambiguous tags stop publication. Let publication finish before starting a promotion. Keep the [changelog](../CHANGELOG.md) under Unreleased until preparing a release.

## Run from Xcode

Open `ASLearner.xcworkspace`, select the ASLearner scheme and press Run. Debug and Release both use the **Resolve app version** build phase. The app's Settings page reads the numeric version and build from its installed bundle, for example `0.0.2 (3)`. The release candidate suffix stays in Git.

- On a tagged commit, [the Xcode helper](../.github/scripts/xcode_version.py) reads the same annotated tag and build number as GitHub Actions.
- A task branch inherits the nearest version tag along the first-parent history. An unrelated tag or a newer version on another branch cannot change that build. Running locally never increments the build number.
- The build uses local Git history and runs offline. If a merge arrives before its tag, Xcode warns on `test` and `main` and uses the previous version. Once the workflow finishes, fetch tags with `git fetch origin --tags` and run again. A checkout without reachable version tags uses the Xcode defaults and emits a warning. Do not distribute a fallback build.

The helper writes a small header in DerivedData only when the values change. Xcode preprocesses [the app's Info.plist](../Config/ASLearner-Info.plist) before signing. The resulting `CFBundleShortVersionString` and `CFBundleVersion` identify the built product. The target editor retains the defaults used for planning new releases. The phase leaves the source tree, tags and project settings unchanged.

## Reproduce explicit CI settings

Download the `ASLearner-version-<commit>-<attempt>` artifact from the successful run and extract `Version.xcconfig`. Its first line identifies the tag and SHA. Use it only with that revision. Alternatively, check out the tagged revision and recreate the file from Git. The following example assumes the first candidate tag exists and the checkout is clean.

```sh
git fetch origin --tags
git switch --detach v0.0.2-rc.1
config_dir="$(mktemp -d)"
python3 -B .github/scripts/version.py export > "$config_dir/Version.xcconfig"
xcodebuild -project ASLearner.xcodeproj -target ASLearner -configuration Release \
  -xcconfig "$config_dir/Version.xcconfig" -showBuildSettings
```

For CI builds that need explicit build settings, pass the matching file with `-xcconfig`. Ordinary Run needs no artifact or manual override. The workflow does not modify the project file, compile the app or distribute builds. The original prototype predates the script and uses its original Xcode values.

## Verification

Run `python3 -B -m unittest discover -s .github/scripts -v` in the repository root. The [tests](../.github/scripts/test_version.py) use disposable Git repositories and a local bare remote. For a read-only preview from an untagged task branch, run `python3 -B .github/scripts/version.py preview --branch test`. Previews are provisional until the merge.

## GitHub enforcement

Both branch rulesets require the [iOS build, app tests and version checks](ContinuousIntegration.md) from GitHub Actions. Passing these checks leaves the release hold in force.

| Target | Active GitHub rule | Snapshot |
| --- | --- | --- |
| `main` | [Hold all updates](https://github.com/WoTRemboy/ASLearner/rules/29428360), require a PR with a merge commit and resolved discussions, prevent force pushes and deletion | [main.json](../.github/rulesets/main.json) |
| `test` | [Require a PR](https://github.com/WoTRemboy/ASLearner/rules/29428398) with resolved discussions, prevent force pushes and deletion | [test.json](../.github/rulesets/test.json) |
| `v*` tags | [Allow creation and prevent updates, force pushes and deletion](https://github.com/WoTRemboy/ASLearner/rules/29428437) | [version-tags.json](../.github/rulesets/version-tags.json) |

The bypass lists are empty. Ordinary PRs require zero GitHub approvals for a single-maintainer workflow. Independent technical review remains part of the team's process. GitHub also applies its extra review setting for unattributed Copilot changes. The rules allow new tags. The workflow checks version selection and release ancestry. Reviewers check release intent and test evidence. The JSON files are snapshots for comparison or [manual import](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository). Editing a file does not reconfigure GitHub.

## Release checklist

1. Merge the approved work into `test`. Record the candidate tag, build, tested SHA, device checks and known limitations. Confirm the workflow succeeded and verify the generated settings.
2. **Stop here during the hold.** Only after explicit release approval, temporarily clear **Restrict updates** in the `main` ruleset. Keep required checks, PR, conversation, deletion and force-push protections active.
3. Open the promotion PR from this repository's `test` into `main`. Freeze further integration during promotion. Confirm the approved head SHA and successful preview. Select **Create a merge commit**. Squash and rebase would discard the second parent required to identify the candidate.
4. Restore **Restrict updates** immediately after the merge or if the promotion is cancelled. The workflow checks that the first parent carries the latest stable tag, the second parent is a tagged candidate from `test` and the merged tree exactly matches that candidate. It creates the stable tag automatically. Check the tag and build before any separately authorised publication.
5. If publication fails, pause further merges and investigate the failed check. For a released version that needs correction, prepare a new version through `test`.
