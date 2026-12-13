# ASLearner engineering guide

ASLearner is an iOS prototype for learning Russian Sign Language. The first release focuses on training. The product owner decides learning outcomes and research scope. Label proposed decisions and unresolved questions clearly. Treat source material and task examples as context.

Start with the [team guide](Docs/Team/START.md), [requirements](Docs/Requirements/README.md) and [product backlog](Docs/Backlog/README.md). The [prototype audit](Docs/Audits/01-Prototype.md) records historical behaviour. Verify the current implementation before acting on a finding.

## Language

Write all project documentation in English. This includes requirements, design decisions, task records, experiment protocols, test reports, review notes, agent instructions and doc comments. Keep chat replies in the user's preferred language. Preserve app localization and the original research sources.

## Architecture

For changes that cross a module boundary, read `Docs/Architecture.md` and `Docs/MigrationPlan.md` if present. Distinguish the proposed graph from the targets actually in the checkout. Keep reusable instruction screens independent of camera capture, sign selection and rewards. Build and test the affected package targets separately from the host app when available. Documentation requests leave code, package manifests and Xcode settings untouched.

## Branches and integration

- Use `test` as the shared integration branch. Start one short-lived `codex/<task>` branch per independent change from the latest integrated `origin/test`. Check the working tree before switching. Preserve local work.
- Keep `main` unchanged. Do not push to it, merge into it, or target it with pull requests while this release hold is in effect. Only an explicit release instruction from the owner can lift the hold.
- For a completed task, prepare a draft pull request with `test` as its explicit base. Verify the base and head before publishing or merging. Use English for branch names, commits and pull requests. Respect the scope of the user's publication request.
- Before integrating into `test`, verify the applicable acceptance criteria, build and test affected targets, and resolve material independent review findings. For documentation or configuration only, validate the changed files and links. Report blocked checks. Retire a task branch after successful integration when cleanup is authorised.

## Commit messages

Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) for new commits, including squash and merge titles. Write a lowercase type, a colon and a space, then a short English summary in the imperative. An optional scope can identify the affected area.

- `feat: add a daily practice goal`
- `fix: prevent duplicate XP rewards`
- `test(lessons): cover repeated attempts`
- `ci: separate version previews from tag publication`

Use `docs` for documentation, `refactor` for restructuring, `perf` for performance, `style` for formatting, `build` for dependencies and build settings, and `chore` for maintenance. Commit types do not change the [versioning policy](Docs/Versioning.md).

## Design handoff

When a change affects a learner's screen, feedback or interaction, involve `ui_ux_designer` before SwiftUI implementation. Follow the [design guide](Docs/Team/Design.md). Capture the affected states and share links to changed flows privately. Use frame names and requirement IDs in public work. Have QA check the result against the agreed frames. Purely internal changes can skip design work.

## Coordination

Use one primary project chat as the orchestrator. Create separate worktree chats only for independent changes that need concurrent writers. See [the team guide](Docs/Team/START.md). Only the orchestrator delegates. Work directly on small requests. For a team assessment or team implementation, use independent subagents as follows, with at most three open at a time.

1. State the user outcome, scope, evidence and uncertainties. Give each agent its question, allowed changes, expected result and dependencies. Start independent analysis in parallel. Use `requirements` for the learner's outcome, `architect` for cross-module contracts, and `qa` for counterexamples. Substitute `vision` or `language_model` when technical feasibility determines the scope. Use the built-in `explorer` for targeted code tracing when helpful.
2. Wait for the requested reports. Resolve discrepancies against the code and sources. Record a short contract with observable outcomes and acceptance IDs before splitting implementation. For assessment-only requests, return the analysis without file changes.
3. On implementation requests, give one engineer ownership of each affected path. Use `ios` for Swift and SwiftUI. Assign model-specific changes to the relevant specialist. Keep a single writer per checkout by default. Assign one owner for Xcode project settings. The `qa` agent may write designated tests after the contract is stable and the prior writer has handed over.
4. After integration, give the diff and acceptance criteria to a fresh `reviewer` who did not author the changes. Address confirmed defects and repeat the affected checks. If delegation is unavailable, disclose the limitation and distinguish self-review from independent review.

## Evidence

- Inspect ASLearner.xcworkspace, the installed dependencies, test targets and available destinations before selecting build commands. Check Pods, llama.xcframework and GGUF weights separately.
- Keep lesson completion, skipped practice, detected poses and validated signs distinct. Report measured quiz results separately from demonstration data. Include negative cases and repeated attempts.
- For camera or learner data, review permissions, local storage, retention and logging. Keep private recordings, personal details and model weights out of Git.
- For model evaluations, record dataset version, signer split, device and measurement conditions. Separate classifier confidence from measured accuracy. Human language validation and device measurements need their own evidence.
- Report each criterion as passed, failed or unverified, with the command, test or observation supporting it. Keep drafts, accepted decisions and measured findings distinct.
