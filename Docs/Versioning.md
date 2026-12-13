# ASLearner versioning and branch rules

**Release hold** · Keep `main` unchanged until the owner explicitly authorises a release. All current pull requests target `test`. The default branch on GitHub is still `main`, so select the base explicitly.

## From task to integration

| Branch | Start from | Pull request base | Purpose |
| --- | --- | --- | --- |
| `codex/KAN-12-build-baseline` | Latest `origin/test` | `test` | Example of one Jira task and its subtasks |
| `codex/github-versioning` | Latest `origin/test` | `test` | Example of repository work without a Jira key |
| `codex/release-0.1.0` | Latest `origin/test` | `test` | Example of a version, build and changelog update |
| `test` | Integrated work | `main` only after release approval | Shared integration and candidate testing |
| `main` | Approved promotion of `test` | — | Protected release history |

Use one short-lived branch per change. Include the Jira key when available and use a short English description in kebab case. Use the same route for fixes. One writer owns a checkout at a time. Reusable agent roles do not need permanent branches. The branch examples and version numbers above illustrate the convention.

1. Check `git status --short --branch` and preserve pending work. Fetch the latest `origin/test`. Wait for required dependencies to land before branching from it.
2. Create the topic branch, push only that branch and open a draft PR with base `test`. Include the issue key, acceptance criteria, version impact and checks.
3. Review the diff against the current base. Run the affected checks, record blocked checks and resolve review conversations. When approved for integration, merge into `test`. Delete only the completed topic branch when cleanup is authorised.

Copy the [PR template](../.github/pull_request_template.md) into the description until it reaches the default branch. [GitHub loads templates from the default branch](https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/creating-a-pull-request-template-for-your-repository).

## Version and build numbers

The app's [Xcode project](../ASLearner.xcodeproj/project.pbxproj) is the source for the numeric marketing version and build. The [changelog](../CHANGELOG.md) records the user-visible changes. The annotated [v0.0.1 tag](https://github.com/WoTRemboy/ASLearner/tree/v0.0.1) identifies the original prototype at `ca964cf`, version `0.0.1`, build `1`. It carries no distribution or App Store claim.

Use [Semantic Versioning](https://semver.org/) for the numeric version. During initial development, use a minor increment for a new capability or a breaking change and describe any migration. Reserve `1.0.0` for the first owner-approved stable contract. After that, increment the major component for incompatible changes.

| Change | Example | Action |
| --- | --- | --- |
| Documentation, tests or internal work with no release | Keep `0.0.1` | No automatic bump for a branch, PR or sprint |
| Compatible fix | `0.0.1` → `0.0.2` | Increase patch |
| New feature | `0.0.1` → `0.1.0` | Increase minor and reset patch |
| Candidate from tested `test` | `v0.1.0-rc.1` | Keep `MARKETING_VERSION` at `0.1.0`. Increment the candidate suffix for another candidate |
| Approved release from `main` | `v0.1.0` | Tag the exact approved commit after promotion |

Keep `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` consistent across Debug and Release. Increase the integer build number for each new distributed build, including a rebuilt candidate with the same marketing version. Keep the tag prefix and candidate suffix outside Xcode's numeric fields. Plan changes under Unreleased until a version is prepared.

## GitHub enforcement

| Target | Active GitHub rule | Snapshot |
| --- | --- | --- |
| `main` | [Hold all updates](https://github.com/WoTRemboy/ASLearner/rules/29428360), require a PR and resolved discussions, prevent force pushes and deletion | [main.json](../.github/rulesets/main.json) |
| `test` | [Require a PR](https://github.com/WoTRemboy/ASLearner/rules/29428398) with resolved discussions, prevent force pushes and deletion | [test.json](../.github/rulesets/test.json) |
| `v*` tags | [Allow creation and prevent updates, force pushes and deletion](https://github.com/WoTRemboy/ASLearner/rules/29428437) | [version-tags.json](../.github/rulesets/version-tags.json) |

The bypass lists are empty. Ordinary PRs require zero GitHub approvals for a single-maintainer workflow. Independent technical review remains part of the team's process. GitHub also applies its extra review setting for unattributed Copilot changes. The rules allow new tags. Reviewers check naming, version increments, release origin and test evidence before tagging. The JSON files are snapshots for comparison or [manual import](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository). Editing a file does not reconfigure GitHub.

## Release checklist

1. Prepare the numeric version, build and changelog on a topic branch. Merge the reviewed PR into `test`. Record the tested commit SHA, clean build, device checks and known limitations.
2. Fetch remote branches and tags. Confirm the desired tag is unused remotely. Compare the expected version and build with both configurations at the exact SHA. Tag only an approved candidate from `test`.
3. **Stop here during the hold.** After explicit release approval, temporarily clear only **Restrict updates** in the `main` ruleset. Keep PR, review conversation, deletion and force-push protections active. Open the promotion PR from `test` to `main`. Verify the head SHA still matches the tested revision. Use a merge commit to preserve ancestry.
4. Restore **Restrict updates** immediately after the merge or if promotion is cancelled. Compare the merged tree with the approved tree and verify the build evidence. Create an annotated final tag at that exact `main` commit and push only the new tag. Publish release notes only when authorised.
5. If a published version needs correction, prepare a new version through `test`. Never repoint or delete the prior tag.

Inspect the current baseline without changing any refs.

```sh
git rev-parse 'v0.0.1^{commit}'
git show v0.0.1:ASLearner.xcodeproj/project.pbxproj | grep -E 'MARKETING_VERSION|CURRENT_PROJECT_VERSION'
git ls-remote --tags origin 'refs/tags/v0.0.1*'
```
