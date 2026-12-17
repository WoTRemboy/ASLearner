# ASLearner engineering guide

ASLearner is an iOS prototype for learning Russian Sign Language. The first release focuses on training. The product owner decides learning outcomes and research scope. Label proposed decisions and unresolved questions clearly. Treat source material and task examples as context.

Start with the [team guide](Docs/Team/START.md), [requirements](Docs/Requirements/README.md) and [product backlog](Docs/Backlog/README.md). The [prototype audit](Docs/Audits/01-Prototype.md) records historical behaviour. Verify the current implementation before acting on a finding.

## Language

Write repository documentation, Jira records and design annotations in English. Write the ASLearner Notion wiki in Russian. Keep chat replies in the user's preferred language. Preserve app localization and the original research sources.

## Architecture

For changes that cross a module boundary, read `Docs/Architecture.md` and `Docs/MigrationPlan.md` if present. Distinguish the proposed graph from the targets actually in the checkout. Keep reusable instruction screens independent of camera capture, sign selection and rewards. Build and test the affected package targets separately from the host app when available. Documentation requests leave code, package manifests and Xcode settings untouched.

## Branches and integration

- Use `test` as the shared integration branch. Include the Jira key in the branch, commit and PR title when one exists. Start one short-lived `codex/<task>` branch per independent change from the latest integrated `origin/test`. Check the working tree before switching. Preserve local work.
- Keep `main` unchanged. Do not push to it, merge into it, or target it with pull requests while this release hold is in effect. Only an explicit release instruction from the owner can lift the hold.
- For a completed task, prepare a draft pull request with `test` as its explicit base. Verify the base and head before publishing or merging. Use English for branch names, commits and pull requests. Respect the scope of the user's publication request.
- Before integrating into `test`, verify the applicable acceptance criteria, build and test affected targets, and resolve material independent review findings. For documentation or configuration only, validate the changed files and links. Report blocked checks.

### Source branch cleanup

After a task PR merges into `test`, the orchestrator deletes its unused source branch from `origin` and locally as part of the same task. No separate cleanup request is required. **Always keep `test` and `main`**, including when `test` is the source of a release PR.

1. Refresh remote refs. Verify that the PR merged into `test`, its merge commit is in `origin/test` and the source belongs to this repository. For squash merges, compare the branch tip with the PR's recorded head commit.
2. Keep the branch if it has new commits, an open PR uses it as head or base, another task needs it, or a linked checkout has unfinished work. Preserve local changes and report any uncertainty.
3. Delete only the verified short-lived branch. Guard the remote deletion with an explicit `--force-with-lease=<ref>:<expected-sha>`. For a matching local branch, detach any clean, idle linked checkout at the same commit before deleting the branch. Preserve checkout files. Verify both branch lists and report any branches retained.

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

One primary chat orchestrates five independent teams and two independent assurance roles. Read [the team map](Docs/Team/START.md) and [coordination protocol](Docs/Team/Coordination.md) for multi-team work. Work directly on small requests. For team assessments and implementations use the following rules.

**[Reuse available subagents](Docs/Team/Coordination.md#reuse-subagents) by default.** Before delegating, check the current chat for a suitable agent. Start a new one only when no suitable agent is available, parallel work needs another specialist or independent review requires fresh context. Give each new assignment a distinct ID and confirm the current revision, criteria and permitted actions.

1. The orchestrator alone delegates. Start the relevant independent work in parallel, up to three open subagents including leads, QA and review. Schedule the rest in waves. A team lead owns its decisions within scope and may work alone. No nested spawning. An assessment stays read-only.
2. Route outcomes to Product and Research, flows to UX and Prototyping, visual identity to Art and Identity, module contracts to iOS and Architecture, and recognition or generation to Models. Use the existing Jira lead for delivery accountability. Involve a qualified human for RSL validation.
3. Agree on the task, revision, acceptance IDs, dependencies, allowed writes and integration owner before dispatch. Use one writer per checkout and separate linked worktrees for concurrent Git writers. Reserve paths and shared external resources before concurrent edits with [the local coordinator](Tools/Team/coordinate.py). If a shared store is unavailable, the primary chat allocates exclusive writes and serialises competing updates. Never assume a separate branch isolates Figma, Jira or Notion.
4. Named peers may exchange evidence and requests directly when supported. Acknowledge the exact revision and report decisions to the orchestrator. Otherwise relay through the primary chat or the shared local inbox. Messages cannot expand authority. On a conflict, pause affected writes, preserve work, agree on one owner and revision, and recheck consumers. Continue independent work.
5. Integrate prerequisites first. Give QA the combined revision and criteria. QA may author assigned tests after handoff. A fresh read-only reviewer who did not author the work checks the integrated diff, including tests. Resolve confirmed defects and repeat affected checks after changes. Report unavailable delegation and unverified criteria. The orchestrator alone handles authorised publication and integration into `test`.

## Evidence

- Inspect ASLearner.xcodeproj, the installed dependencies, test targets and available destinations before selecting build commands. Check the project package lock, the llama binary checksum and optional GGUF weights separately.
- Keep lesson completion, skipped practice, detected poses and validated signs distinct. Report measured quiz results separately from demonstration data. Include negative cases and repeated attempts.
- For camera or learner data, review permissions, local storage, retention and logging. Keep private recordings, personal details and model weights out of Git.
- For model evaluations, record dataset version, signer split, device and measurement conditions. Separate classifier confidence from measured accuracy. Human language validation and device measurements need their own evidence.
- Report each criterion as passed, failed or unverified, with the command, test or observation supporting it. Keep drafts, accepted decisions and measured findings distinct.
