# ASLearner · Codex teams

The product owner decides learner outcomes, research scope, names and releases. The primary chat translates that direction into bounded assignments, resolves cross-team conflicts and integrates the result. Five teams own different decisions. QA and the independent reviewer report directly to the primary chat.

## Who does what

Use the [project role definitions](../../.codex/agents) below. The first member of each delivery team leads the area and can execute its work. Leads work within the same scheduling limit as other specialists. For quiz-only work the language model specialist can lead the investigation.

| Team | Role | Owns or delivers |
| --- | --- | --- |
| Product and Research | requirements | Learner outcomes, acceptance IDs, open decisions and product handoffs |
| Product and Research | learning_researcher | Lesson evidence, RSL source coverage, study design and human review records |
| UX and Prototyping | ui_ux_designer | Learner journeys, screens, functional components and design integration |
| UX and Prototyping | ux_prototyper | Interactive flows, transitions, accessible alternatives and recovery states |
| Art and Identity | art_director | Identity direction, naming recommendations, logo and character masters |
| Art and Identity | illustrator | Editable poses, sign sequences and lesson illustrations |
| iOS and Architecture | architect | Module interfaces, dependency order and integration risks |
| iOS and Architecture | ios | Assigned Swift and SwiftUI code, app wiring and build configuration |
| Models | vision | Camera observations, recognition limits and evaluation |
| Models | language_model | Grounded question generation, fallback and model evaluation |
| Independent assurance | qa | Acceptance checks, assigned tests and reproducible failures |
| Independent assurance | reviewer | Fresh read-only review of the combined revision and its evidence |

Product and Architecture leads advise without editing files. Other roles follow their individual write limits. A named owner of a decision may have a different authorised editor. The orchestrator delegates directly to each active role. No lead starts a second tree of agents.

## Start a task

1. Open a trusted checkout of the latest integrated `test`. When a session predates a role or instruction change, use a fresh session from that checkout. Check the [project rules](../../AGENTS.md) and the [coordination protocol](Coordination.md).
2. Give the orchestrator one outcome and any restrictions. It selects only the relevant roles. Agree on the base revision, criteria, dependency versions and named editors. For design work read the [design guide](Design.md).
3. At most **three subagents** can be open at once in a session under [the project configuration](../../.codex/config.toml). That includes any leads and assurance roles. Work in dependency order. Collect finished work and free slots before starting the next group. Reuse a role for separate tasks with distinct assignment IDs.
4. Run independent analysis in the same checkout. Use one writer for a single checkout. For parallel Git edits, use separate linked worktrees with disjoint paths. Make a new task branch from the latest `origin/test` when its dependencies are ready. A separate checkout needs its own dependencies, Derived Data and simulator for concurrent UI testing.
5. Exchange the exact revision and evidence with affected peers. Bring unresolved scope, incompatible contracts or missing review evidence to the primary chat. Never assume that other chats can see this conversation.
6. Ask the reviewer to check permissions, logs and retention for camera or learner data changes. Arrange a dedicated privacy review before introducing learner recordings or data transfers.
7. Assemble the combined revision, run QA and request a fresh independent review. Resolve material findings and repeat affected checks. Follow [versioning](../Versioning.md) and [CI](../ContinuousIntegration.md) for an authorised draft PR targeting `test`. Keep `main` on hold.

## Example requests

**Read-only assessment**

> Assess KAN-13 without editing files. Run requirements, architect and qa in parallel. Agree on IS-1 through IS-5, the InformationScreens interface and regression tests. Send evidence and unresolved design questions to the primary chat. Keep the current implementation and the planned module separate.

**Two design teams**

> Plan the tutor lesson for KAN-94 against the approved KAN-93 component revision. Ask Art for supported poses and UX for the lesson flow. Have the learning researcher identify unreviewed demonstrations. Exchange the versioned handoffs and reconcile them before editing. Keep the reference file and current screens intact.

**Implementation after approval**

> Implement the agreed MOD-01 contract. Give ios the manifest, Xcode project and production paths. After handoff, have qa implement the designated tests and run the checks. Ask a fresh reviewer to inspect the combined diff. Report IS-1 through IS-5 with evidence. Preserve scoring and camera layout. Do not publish.

[PRACTICE-01](PRACTICE-01.md) covers skip, retry and delayed callbacks. Check the acceptance IDs again when a contract changes.

## What the setup enforces

Role files define reusable instructions. Permissions come from the parent session. Read-only instructions guide behaviour within that sandbox. The project limit applies to one session. The [coordination tool](../../Tools/Team/coordinate.py) detects conflicting reservations across cooperating linked checkouts. A role file alone cannot lock a document, enforce a GitHub branch rule or start a permanent background agent.

Inspect agent threads in the app or use `/subagents` in an interactive CLI session. Compare lead time, rework and review findings on similar changes before changing concurrency.

[Codex subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents) · [Project instructions](https://learn.chatgpt.com/docs/agent-configuration/agents-md) · [Configuration](https://learn.chatgpt.com/docs/config-file/config-basic) · [Worktrees](https://learn.chatgpt.com/docs/environments/git-worktrees)
