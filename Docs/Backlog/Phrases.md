# Guided RSL phrase recognition

[Stage 2 in Jira](https://tverpokhdeb.atlassian.net/browse/KAN-105) · [Release 1 backlog](README.md) · [Architecture](../Architecture.md#continuous-phrase-input) · [Input checks](../Requirements/KAN-106.md)

The owner added guided phrase recognition to the ML backlog on 17 December 2026. A learner watches a complete Maya example, repeats a known phrase in one continuous attempt and can retry or practise without a camera. This work has no release 1 dependency in the reverse direction. Free conversation and translation remain separate research questions.

## Delivery order

Use the Jira labels `rsl-ml` and `rsl-phrases` together. The priorities below order stage 2 work. They leave the first release scope and its Must counts unchanged. Jira tracks live status, evidence and sprint membership.

| Work | Outcome | Lead | Priority | Blocked by |
| --- | --- | --- | --- | --- |
| [ML-07 · KAN-106](https://tverpokhdeb.atlassian.net/browse/KAN-106) | Keep one variable-length observation stream per attempt | iOS and Architecture | High | None |
| [ML-08 · KAN-107](https://tverpokhdeb.atlassian.net/browse/KAN-107) | Define reviewed prompts, variants and valid feedback | Product and Research | High | None |
| [ML-09 · KAN-108](https://tverpokhdeb.atlassian.net/browse/KAN-108) | Prepare permitted continuous recordings and separate unseen signers | Models | High | ML-08 |
| [ML-10 · KAN-109](https://tverpokhdeb.atlassian.net/browse/KAN-109) | Align observed occurrences with valid variants and allow abstention | Models | Medium | ML-07, ML-09 |
| [ML-11 · KAN-110](https://tverpokhdeb.atlassian.net/browse/KAN-110) | Measure phrase matches and the reliability of each correction | Independent QA | Medium | ML-10 |
| [ML-12 · KAN-111](https://tverpokhdeb.atlassian.net/browse/KAN-111) | Check offline Core ML parity, latency, privacy and interruptions | iOS and Architecture | Medium | ML-10, [ML-06 · KAN-104](https://tverpokhdeb.atlassian.net/browse/KAN-104) |
| [ML-13 · KAN-112](https://tverpokhdeb.atlassian.net/browse/KAN-112) | Watch and replay a continuous Maya demonstration | UX and Prototyping with Art | Medium | ML-08 |
| [ML-14 · KAN-113](https://tverpokhdeb.atlassian.net/browse/KAN-113) | Rehearse an optional prompted phrase on iPhone | iOS and Architecture | Medium | ML-11, ML-12, ML-13 |

## Evidence for learner feedback

1. A qualified RSL reviewer checks natural signing, acceptable variants, repeated signs, overlapping movements, facial cues and the complete Maya sequence. Russian word order and individual Slovo clips cannot establish phrase validity.
2. Record permitted uses and consent before processing continuous footage. Separate signers and source recordings across training, tuning and the frozen evaluation. Account for upstream exposure. Keep recordings, derived features, personal identifiers and weights out of Git and Jira.
3. Evaluate the same motion against different prompts, valid variants, omissions, insertions, substitutions, reordered signs, interruptions and unrelated movement. Report per-phrase counts, false accepts, false rejects, abstentions and coverage. Justify any specific correction separately.
4. Enable a response only for a reviewed prompt, eligible model and tested device. Keep self-comparison available when evidence is missing. Phrase rehearsal leaves individual sign mastery, XP, streaks and course progress unchanged.

**Open decisions** include the pilot inventory, data sources and rights, model architecture, thresholds, device budgets and release timing. The product owner and RSL reviewer decide which exercises and feedback can be offered after evaluation.
