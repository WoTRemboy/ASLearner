# ASLearner · Codex team guide

The primary chat owns the task, delegates bounded questions and integrates the results. The product owner decides language scope, learning policy and research goals. Select from eight specialist roles and run up to three subagents at a time.

## Which roles to use

| Role | When to involve it | Expected output |
| --- | --- | --- |
| requirements | Before deciding what a learner should experience | User goal, requirement IDs, hypotheses and decisions for the owner |
| ui_ux_designer | When a screen, interaction, state or user journey changes | Editable Figma frames, affected UX flows, accessibility checks and node links |
| architect | When a target or public interface changes | Dependencies, contract, ownership and order of integration |
| ios | For Swift, SwiftUI, app wiring or state | A traced execution path or a focused implementation |
| qa | Before implementation and again after integration | Reproduction steps, executable tests and observed outcomes |
| reviewer | After the change, independent of its authors | Defects with evidence, missing checks and remaining risks |
| vision | When interpreting camera data or evaluating models | Observable signals, negative examples, signer split and latency protocol |
| language_model | When modifying local question generation | Test cases for grounded questions, failure handling and inference quality |

Use the built-in explorer for occasional repository mapping. Keep Swift and SwiftUI with one owner while they share view state. Ask the reviewer to check camera permissions, logs and data retention whenever a task touches them. Commission a dedicated privacy review when the product scope expands to recording or transferring learner data.

## Design decisions

Follow the [design guide](Design.md) for learner-facing changes. The orchestrator first reconciles requirements, feasibility and test cases. When three specialists are already active, schedule the designer in the next group. Include the agreed design links and any open questions in the implementation handoff. Ask QA to compare the delivered states with those links. Reuse the current design for changes that preserve appearance and behavior.

## One conversation for decisions

Keep the project goal, open decisions and integrated results in the primary chat. The orchestrator gives each temporary agent a bounded question and collects its answer. A role is reusable across tasks. There is no standing chat or branch for each specialist.

| Situation | Workspace | Who writes |
| --- | --- | --- |
| Requirements, architecture or test design | Shared checkout, parallel analysis | The lead consolidates requested documents |
| One feature or bug | One task branch | One author at a time, QA by handoff, reviewer reads |
| Independent implementations | One worktree chat per independent task, each on its own branch | A designated author in each checkout |

## Integration through test

```text
origin/test
  +-- codex/information-screens -- draft PR --> test
  +-- codex/quiz-generation ----- draft PR --> test

main    release on hold
```

The example branches illustrate the workflow. Start each task from the latest integrated `origin/test` once its prerequisites have landed. Target `test` explicitly even if GitHub suggests `main`. The [project rules](../../AGENTS.md) apply to every task, including this setup. The project owner decides when to lift the release hold.

Task branches based on the integrated `test` branch inherit the eight role definitions, the project instructions and the shared documentation. Run the orchestrator in the trusted project checkout. Pass the scoped contract and acceptance criteria to the assigned agents. Share private design links only with authorised collaborators. Check the [versioning rules](../Versioning.md) and [required checks](../ContinuousIntegration.md) before merging.

## Running the team

Open the trusted checkout containing `AGENTS.md` and `.codex/`. If a session predates these files, start a fresh session from that checkout to load the project instructions and roles. Keep one active lead. Check the child threads in the app or use `/subagents` in an interactive CLI session. Subagents inherit the parent permissions. Use read-only access in the parent when enforced isolation is needed.

## First assessment · No file changes

> Run a team assessment of MOD-01. Read Docs/Architecture.md and Docs/MigrationPlan.md. Spawn requirements, architect and qa in parallel. Have requirements define the learner-visible outcomes, architect check the InformationScreens boundary against the actual SwiftUI callers, and qa design tests for layout, cancellation and repeated actions. All agents must leave files unchanged. Wait for all three. Reconcile the reports into one proposed interface, acceptance criteria and a list of unresolved issues. Distinguish existing code from the proposed design.

## Implementation example · For a later task

Use this prompt only after a decision to start implementation and with a reproducible host baseline.

> Run a team implementation of MOD-01 within the agreed scope. Have architect confirm the current dependency graph and qa define regression cases. Assign ios sole ownership of the package manifest, Xcode project and production code. After handoff, have qa implement the assigned tests and run available checks. Give a fresh reviewer the integrated diff and acceptance criteria. Resolve confirmed issues and repeat affected checks. Report IS-1 through IS-5 with evidence. Keep scoring, camera layout and the target device family unchanged. Do not publish changes.

## Operating rules

- Use the shared checkout for analysis and a single writer. When two changes truly need independent edits, open separate worktree chats from a common revision containing the agreed contracts. Set up dependencies in each checkout. Use distinct Derived Data paths for parallel builds and separate simulators for parallel UI tests.
- Integrate the contract before splitting tasks. Keep one owner for shared manifests and project files. Keep runtime events separate from build dependencies.
- Record the accepted decision, affected targets and evidence in the project documentation. Avoid duplicating active task status across multiple systems. Promote a repeated procedure into a skill once its steps are stable.
- Compare elapsed time, rework, defects discovered and usage on similar tasks before raising concurrency. The example prompt is a workflow proposal. No elapsed-time gain has been measured.

For a second, behaviour-focused exercise, see [PRACTICE-01](PRACTICE-01.md).

## OpenAI references

[Subagents and custom roles](https://learn.chatgpt.com/docs/agent-configuration/subagents) · [Project instructions](https://learn.chatgpt.com/docs/agent-configuration/agents-md) · [Configuration](https://learn.chatgpt.com/docs/config-file/config-basic) · [Worktrees](https://learn.chatgpt.com/docs/environments/git-worktrees)
