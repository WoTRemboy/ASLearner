# ASLearner · Product backlog

**13 December 2026** · Russian Sign Language (RSL) trainer for iPhone · [Requirements baseline](../Requirements/README.md)

A beginner can study an approved sign offline, practise with the camera or skip for zero XP, and return to a trustworthy history. Release 1 focuses on learning individual signs. The [stage 2 ML backlog](Phrases.md) covers prompted phrases separately. Two-way translation remains out of scope.

[Stories, technical tasks and acceptance criteria](Items.md) · [Requirements](../Requirements/README.md) · [Prototype audit](../Audits/01-Prototype.md) · [Architecture](../Architecture.md) · [Migration](../MigrationPlan.md)

Jira project **KAN** tracks ownership, status, rank and sprint membership. This snapshot records the planned scope. Use the bracketed IDs to reconcile changes with Jira. The 38 planning items comprise 19 stories and 19 standalone tasks. Each story has two subtasks. Count effort at the planning item level only.

The [on-device learning agents backlog](LearningAgents.md) tracks a separate pilot for understanding signs and revisiting mistakes. The [proposed teaching policy](../Requirements/LearningPolicy.md) includes worked examples and replay cases.

## First sprint proposal

**Sprint 1 · Shared lesson screens** aims to demonstrate the same independently built instruction screen in theory and practice. The sprint is prepared for planning. Dates, capacity and estimates remain open.

| Order | Item | Evidence for the demo |
| --- | --- | --- |
| 1 | [MOD-00](Items.md#mod-00) · KAN-12 | A second checkout reproduces the workspace build. Show the regression fixtures and record any missing dependencies. |
| 2 | [MOD-01](Items.md#mod-01) · KAN-13 | Build InformationScreens alone, link both callers and show IS-1 through IS-5. |
| 3 | [US05](Items.md#us05) · KAN-14 | Open, cancel and reopen help. Preserve the attempt, camera state and XP. |

Keep extraction and contextual help in separate changes. Isolated design can proceed while a host dependency is missing. Leave affected integration checks open. Outside the sprint, the owner can refine [reward policy](Items.md#pol-01), arrange [RSL review](Items.md#us01) and select the [device matrix](Items.md#qa-01) in parallel.

## Portfolio

| Epic | Jira | Outcome | Stories | Tasks | Subtasks |
| --- | --- | --- | ---: | ---: | ---: |
| [E01](Items.md#e01) | KAN-4 | Build the trainer as independent Swift modules | 0 | 7 | 0 |
| [E02](Items.md#e02) | KAN-5 | Learn from reviewed Russian Sign Language examples | 3 | 1 | 6 |
| [E03](Items.md#e03) | KAN-6 | Follow a course and resume offline | 4 | 1 | 8 |
| [E04](Items.md#e04) | KAN-7 | Practise with the camera or skip for zero XP | 3 | 0 | 6 |
| [E05](Items.md#e05) | KAN-8 | Take reliable quizzes and revisit mistakes | 5 | 0 | 10 |
| [E06](Items.md#e06) | KAN-10 | Understand progress, rewards and remaining work | 4 | 0 | 8 |
| [E07](Items.md#e07) | KAN-9 | Verify a private and accessible iPhone release | 0 | 4 | 0 |
| [E08](Items.md#e08) | KAN-11 | Evaluate recognition, performance and learning | 0 | 6 | 0 |

| Order | Jira priority | Items | Planning rule |
| --- | --- | ---: | --- |
| P0 | Highest | 18 | Resolve prerequisites and risks to truthful assessment, safe capture and durable results first. Required for release. |
| P1 | High | 13 | Finish the core journey and release checks. Required for release. |
| P2 | Medium | 1 | FR-22 is the only Should. Record any deferral. |
| Study | Low | 6 | Research can proceed when its inputs exist. Provisional targets do not gate release. |

Epic priority reflects the most urgent child. Each subtask inherits its story's priority and prerequisites. The Jira labels `p0`, `p1`, `p2` and `study` also apply to subtasks. Use `aslearner` to filter the full set, `rsl-v1` for product work and `experiment` for studies.

## Dependency order

Read each row as work that becomes possible once its own blockers clear. Items in earlier rows may still be running. These levels describe the dependency graph and carry no duration or sprint commitment. Each prerequisite in [Items](Items.md) blocks its dependent in Jira. Parent links express scope.

| Level | Must | Should | Study |
| ---: | --- | --- | --- |
| 0 | [MOD-00](Items.md#mod-00), [POL-01](Items.md#pol-01), [US01](Items.md#us01), [QA-01](Items.md#qa-01) | — | — |
| 1 | [MOD-01](Items.md#mod-01), [CV-01](Items.md#cv-01), [US02](Items.md#us02) | — | — |
| 2 | [MOD-02](Items.md#mod-02), [US05](Items.md#us05) | — | — |
| 3 | [MOD-03A](Items.md#mod-03a), [MOD-03B](Items.md#mod-03b), [MOD-03C](Items.md#mod-03c) | — | — |
| 4 | [US06](Items.md#us06), [US04](Items.md#us04), [US07](Items.md#us07), [US11](Items.md#us11), [MOD-04](Items.md#mod-04) | — | — |
| 5 | [US08](Items.md#us08), [US09](Items.md#us09), [US12](Items.md#us12), [US03](Items.md#us03) | [US19](Items.md#us19) | [LAYOUT-01](Items.md#layout-01) |
| 6 | [US13](Items.md#us13), [US10](Items.md#us10) | — | [PERF-01](Items.md#perf-01), [PERF-02](Items.md#perf-02), [PERF-03](Items.md#perf-03), [VISION-01](Items.md#vision-01) |
| 7 | [US15](Items.md#us15), [US14](Items.md#us14), [US16](Items.md#us16) | — | — |
| 8 | [US17](Items.md#us17) | — | — |
| 9 | [US18](Items.md#us18) | — | — |
| 10 | [QA-02](Items.md#qa-02), [QA-03](Items.md#qa-03) | — | — |
| 11 | [QA-04](Items.md#qa-04) | — | [LEARN-01](Items.md#learn-01) |

- **Module sequence.** MOD-00 → MOD-01 → MOD-02 opens three parallel tracks for progress, questions and practice. MOD-04 joins those tracks. One iOS integrator owns the manifest, Xcode settings and app wiring. Use [the target graph](../Architecture.md) when reviewing imports.
- **Content and evidence.** US01 requires a qualified RSL reviewer. CV-01 and US08 validate each graded exercise. The ten-node path, ten candidate entries and four illustrations are fixtures. Synthetic outcomes can test US09 before a device method is ready. QA-03 still requires a real supported exercise.
- **Product decisions.** The owner confirmed [D1–D9](../Requirements/README.md#product-decisions). POL-01 covers progression, scoring and rewards. Verify the [retry scenarios](../Team/PRACTICE-01.md) and [worked cases](../Requirements/Functional.md#quiz-history-and-rewards) in the implementing stories.
- **Independent review.** QA-02 and QA-03 can run in parallel. QA-04 requires both, including all mandatory evidence. FR-22 and the studies have no outgoing dependency on a Must.

## How to work a card

1. Choose a planning item whose blockers are resolved or can be completed within the sprint. Confirm the expected result, lead role and acceptance cases. Split further if needed before estimating.
2. Use To Do, In Progress, In Review and Done. Record blockers with a link and the missing decision or evidence. Keep the two subtasks within the story. Test design may run alongside implementation.
3. Attach checks to each acceptance criterion with the revision, environment, outcome and evidence. Mark blocked cases unverified. Record command output or a sanitised observation. Keep private data, raw recordings and model binaries out of Jira and Git.
4. Follow [the team workflow](../Team/START.md) for independent review and integration into `test`. Keep `main` on hold. Close a story when its subtasks and acceptance criteria pass. Release recommendation requires all 23 Must FRs and 12 Must NFRs.
5. For studies, follow the [measurement rules](../Requirements/NonFunctional.md#measurement-rules). Report device, OS, builds, model and content versions, timing boundaries, sample sizes, exclusions and interruptions. Obtain purpose-specific opt-in before new data collection. Study completion means a reproducible report with limitations, regardless of the result.

## Traceability

The table maps each requirement to the planning items that directly address it. Subtasks inherit these references. Use the checklist in QA-04 for the final review.

| Basis | Planning items |
| --- | --- |
| [FR-01](../Requirements/Functional.md) | [US03](Items.md#us03) |
| [FR-02](../Requirements/Functional.md) | [MOD-03A](Items.md#mod-03a), [US04](Items.md#us04) |
| [FR-03](../Requirements/Functional.md) | [MOD-02](Items.md#mod-02), [MOD-03A](Items.md#mod-03a), [US06](Items.md#us06), [US14](Items.md#us14) |
| [FR-04](../Requirements/Functional.md) | [US02](Items.md#us02) |
| [FR-05](../Requirements/Functional.md) | [US01](Items.md#us01), [CV-01](Items.md#cv-01), [US10](Items.md#us10) |
| [FR-06](../Requirements/Functional.md) | [MOD-03C](Items.md#mod-03c), [US07](Items.md#us07) |
| [FR-07](../Requirements/Functional.md) | [MOD-03C](Items.md#mod-03c), [US07](Items.md#us07) |
| [FR-08](../Requirements/Functional.md) | [US08](Items.md#us08) |
| [FR-09](../Requirements/Functional.md) | [MOD-02](Items.md#mod-02), [CV-01](Items.md#cv-01), [US08](Items.md#us08), [LEARN-01](Items.md#learn-01) |
| [FR-10](../Requirements/Functional.md) | [MOD-02](Items.md#mod-02), [POL-01](Items.md#pol-01), [US09](Items.md#us09) |
| [FR-11](../Requirements/Functional.md) | [POL-01](Items.md#pol-01), [US09](Items.md#us09) |
| [FR-12](../Requirements/Functional.md) | [MOD-03B](Items.md#mod-03b), [US11](Items.md#us11) |
| [FR-13](../Requirements/Functional.md) | [MOD-03B](Items.md#mod-03b), [US11](Items.md#us11) |
| [FR-14](../Requirements/Functional.md) | [US14](Items.md#us14) |
| [FR-15](../Requirements/Functional.md) | [US12](Items.md#us12) |
| [FR-16](../Requirements/Functional.md) | [MOD-02](Items.md#mod-02), [POL-01](Items.md#pol-01), [US13](Items.md#us13), [LEARN-01](Items.md#learn-01) |
| [FR-17](../Requirements/Functional.md) | [POL-01](Items.md#pol-01), [US15](Items.md#us15) |
| [FR-18](../Requirements/Functional.md) | [MOD-03A](Items.md#mod-03a), [POL-01](Items.md#pol-01), [US09](Items.md#us09), [US16](Items.md#us16) |
| [FR-19](../Requirements/Functional.md) | [MOD-03A](Items.md#mod-03a), [POL-01](Items.md#pol-01), [US16](Items.md#us16) |
| [FR-20](../Requirements/Functional.md) | [POL-01](Items.md#pol-01), [US15](Items.md#us15), [US17](Items.md#us17) |
| [FR-21](../Requirements/Functional.md) | [US18](Items.md#us18) |
| [FR-22](../Requirements/Functional.md) | [US19](Items.md#us19) |
| [FR-23](../Requirements/Functional.md) | [MOD-01](Items.md#mod-01), [US05](Items.md#us05), [QA-02](Items.md#qa-02) |
| [FR-24](../Requirements/Functional.md) | [MOD-03C](Items.md#mod-03c), [POL-01](Items.md#pol-01), [US10](Items.md#us10) |
| [NFR-01](../Requirements/NonFunctional.md) | [US02](Items.md#us02), [US06](Items.md#us06), [US03](Items.md#us03), [US11](Items.md#us11), [QA-03](Items.md#qa-03) |
| [NFR-02](../Requirements/NonFunctional.md) | [MOD-03C](Items.md#mod-03c), [US03](Items.md#us03), [US07](Items.md#us07), [QA-03](Items.md#qa-03) |
| [NFR-03](../Requirements/NonFunctional.md) | [US06](Items.md#us06), [QA-03](Items.md#qa-03) |
| [NFR-04](../Requirements/NonFunctional.md) | [MOD-03A](Items.md#mod-03a), [US06](Items.md#us06), [US09](Items.md#us09), [US10](Items.md#us10), [US13](Items.md#us13), [US16](Items.md#us16), [US17](Items.md#us17), [QA-03](Items.md#qa-03) |
| [NFR-05](../Requirements/NonFunctional.md) | [MOD-03C](Items.md#mod-03c), [US07](Items.md#us07), [US12](Items.md#us12), [QA-03](Items.md#qa-03) |
| [NFR-06](../Requirements/NonFunctional.md) | [MOD-01](Items.md#mod-01), [MOD-02](Items.md#mod-02), [MOD-03A](Items.md#mod-03a), [MOD-03B](Items.md#mod-03b), [MOD-03C](Items.md#mod-03c), [MOD-04](Items.md#mod-04), [US05](Items.md#us05), [QA-04](Items.md#qa-04) |
| [NFR-07](../Requirements/NonFunctional.md) | [MOD-02](Items.md#mod-02), [MOD-03B](Items.md#mod-03b), [MOD-04](Items.md#mod-04), [US04](Items.md#us04), [US18](Items.md#us18), [QA-04](Items.md#qa-04) |
| [NFR-08](../Requirements/NonFunctional.md) | [PERF-01](Items.md#perf-01) |
| [NFR-09](../Requirements/NonFunctional.md) | [PERF-02](Items.md#perf-02) |
| [NFR-10](../Requirements/NonFunctional.md) | [US01](Items.md#us01), [CV-01](Items.md#cv-01), [US08](Items.md#us08), [QA-04](Items.md#qa-04), [LEARN-01](Items.md#learn-01) |
| [NFR-11](../Requirements/NonFunctional.md) | [VISION-01](Items.md#vision-01) |
| [NFR-12](../Requirements/NonFunctional.md) | [US11](Items.md#us11), [QA-04](Items.md#qa-04) |
| [NFR-13](../Requirements/NonFunctional.md) | [MOD-00](Items.md#mod-00), [MOD-04](Items.md#mod-04), [QA-01](Items.md#qa-01), [QA-03](Items.md#qa-03), [QA-04](Items.md#qa-04) |
| [NFR-14](../Requirements/NonFunctional.md) | [MOD-01](Items.md#mod-01), [US05](Items.md#us05), [US02](Items.md#us02), [QA-01](Items.md#qa-01), [QA-02](Items.md#qa-02), [LAYOUT-01](Items.md#layout-01) |
| [NFR-15](../Requirements/NonFunctional.md) | [MOD-01](Items.md#mod-01), [US05](Items.md#us05), [QA-01](Items.md#qa-01), [QA-02](Items.md#qa-02), [LAYOUT-01](Items.md#layout-01) |
| [NFR-16](../Requirements/NonFunctional.md) | [PERF-03](Items.md#perf-03) |
| [A01](../Audits/01-Prototype.md) | [MOD-00](Items.md#mod-00), [MOD-02](Items.md#mod-02), [POL-01](Items.md#pol-01), [US09](Items.md#us09), [US16](Items.md#us16) |
| [A02](../Audits/01-Prototype.md) | [MOD-00](Items.md#mod-00), [MOD-02](Items.md#mod-02), [POL-01](Items.md#pol-01), [US13](Items.md#us13), [US15](Items.md#us15), [US17](Items.md#us17) |
| [A03](../Audits/01-Prototype.md) | [MOD-00](Items.md#mod-00), [US01](Items.md#us01), [CV-01](Items.md#cv-01), [US08](Items.md#us08), [US10](Items.md#us10), [VISION-01](Items.md#vision-01) |
| [A04](../Audits/01-Prototype.md) | [MOD-00](Items.md#mod-00), [MOD-03B](Items.md#mod-03b), [US11](Items.md#us11) |
| [A05](../Audits/01-Prototype.md) | [MOD-03A](Items.md#mod-03a), [US06](Items.md#us06), [US16](Items.md#us16), [QA-03](Items.md#qa-03) |
| [A06](../Audits/01-Prototype.md) | [MOD-03C](Items.md#mod-03c), [US03](Items.md#us03), [US07](Items.md#us07), [QA-03](Items.md#qa-03) |
| [A07](../Audits/01-Prototype.md) | [CV-01](Items.md#cv-01), [US08](Items.md#us08), [VISION-01](Items.md#vision-01) |
| [A08](../Audits/01-Prototype.md) | [MOD-03B](Items.md#mod-03b), [US11](Items.md#us11), [US12](Items.md#us12), [US14](Items.md#us14), [QA-03](Items.md#qa-03), [PERF-02](Items.md#perf-02) |
| [A09](../Audits/01-Prototype.md) | [MOD-00](Items.md#mod-00), [MOD-01](Items.md#mod-01), [MOD-04](Items.md#mod-04), [QA-03](Items.md#qa-03) |
| [A10](../Audits/01-Prototype.md) | [MOD-04](Items.md#mod-04), [US16](Items.md#us16), [US17](Items.md#us17), [US18](Items.md#us18), [US19](Items.md#us19) |
| [A11](../Audits/01-Prototype.md) | [MOD-01](Items.md#mod-01), [US05](Items.md#us05), [US02](Items.md#us02), [QA-02](Items.md#qa-02), [LAYOUT-01](Items.md#layout-01) |
| [A12](../Audits/01-Prototype.md) | [PERF-01](Items.md#perf-01), [PERF-02](Items.md#perf-02), [PERF-03](Items.md#perf-03) |
