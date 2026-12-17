# Which exercises can the tutor generate?

[E12](../Backlog/LearningAgents.md) · [Learner record](LearnerEvidence.md) · [Selection policy](LearningPolicy.md) · [Candidate register](../Content/ReceptiveCandidates.csv) · [Local proposal contract](ExerciseGeneration.md)

**Design proposal · 17 December 2026 · KAN-117 and KAN-122.** The pilot goal is comprehension and review of errors. Use one exercise format for that measurement. Vary examples within it, then test other skills separately. This document proposes a lesson and a review packet. No exercise here has language approval.

## Formats and what a response means

| Format | What the learner does | What can vary | Meaning of the result and release condition |
| --- | --- | --- | --- |
| Study and guided replay | Watch a labelled example, slow down, replay or read the cue. | Choose the relevant study card and reviewed explanation. | Exposure only. Existing Maya material is provisional. No independent update. |
| **Clip → meaning** | Watch one unlabelled example and choose one of four Russian meanings. | Select three signs, reviewed teaching clips, neutral prompts and approved option forms. | Pilot `clipToMeaning`. First independent response for the prompted family only. Requires the full review below. |
| Guided contrast | After the batch, compare two reviewed examples side by side or in sequence. Replay the feature named in an approved explanation. | Use only a pair with a specific reviewed comparison and accessible alternative. | Remediation only. An incorrect option can suggest a comparison while still in memory. Never attribute a cause or store a confusion pair. |
| Named sign → movement description | Choose a written cue associated with a displayed name. | The [existing template](../../Packages/ASLearnerKit/Sources/QuizGeneration/QuestionTemplate.swift) can select reviewed items for a completed lesson. | Separate graded cue recognition under [KAN-43](KAN-43.md). A choice based on words cannot certify reading a clip. |
| Meaning → clip | Read one meaning and select one of four playable clips. | Vary order and equivalent examples. Match framing and playback controls for all alternatives. | Later `meaningToClip`. Check all clips are playable before a choice. An acceptable regional variant cannot be a distractor. |
| Visual discrimination | See two unfamiliar examples and decide whether they express the same reviewed meaning. | Balance same and different pairs, examples and performers. | Later pair-specific rubric. Correct discrimination alone cannot identify the meaning of either clip. Review both sides and the relation. |
| Matching | Match three examples to three meanings in one set. | Shuffle both sides independently. Keep each mapping unambiguous. | Later set-level exercise. Elimination and corrections make the final match dependent on earlier choices. Never emit three independent successes. |
| Prompted signing | See a meaning without a demonstration and produce the sign. | Select only a supported prompt and approved variant rubric. | Separate production evidence after [KAN-98](https://tverpokhdeb.atlassian.net/browse/KAN-98) validation. Viewing a model first turns the task into rehearsal. Skip or uncertainty gives no independent result. |
| Phrases | Interpret a full utterance in context, or sign a prompted phrase in a separate task. | Select whole reviewed clips and permitted utterance-level alternatives. | Future comprehension and [continuous production](../Backlog/Phrases.md) use distinct rubrics. Concatenating isolated GIFs cannot establish grammatical RSL. |
| Delayed transfer | Choose the meaning of an unseen permitted example at the agreed follow-up. | Independent evaluation protocol selects a reserved probe. | Evaluation only. No tutor generation, teaching update, rewards or immediate feedback during the probe set. |

**Difficulty is a design variable.** A recent replay of a familiar example, a delayed choice on the same example and a delayed choice on another approved teaching example answer different questions. Compare them explicitly. Preserve replay and speed controls. Avoid time pressure, increasing text complexity or ambiguous alternatives as difficulty adjustments. A second teaching example is still training material even if the individual learner has never seen it.

## Four ways to practise the same skill

Use the [planner's reasons](LearningPolicy.md#choose-three-distinct-items) after the first choice. Keep the presentation neutral before the choice. All examples below are hypothetical.

| Reason | Situation | Action after the response |
| --- | --- | --- |
| `first` | B has no independent answer in this revision. | Explain the reviewed meaning. A correct response schedules the first check. |
| `revisit` | B was missed. Another independent response is needed. | Prefer a different eligible teaching example if possible. Explain why B returned. A repeated error rotates behind older misses. |
| `due` | The batch started at or beyond the saved deadline. | An independent success lengthens the interval up to the proposed cap. A miss returns B to review. |
| `early` | Waiting items are needed to fill a valid batch. | Explain that this is extra practice. Early success keeps the due time. A miss still matters. |

These are scheduling reasons within one format. Choosing a new teaching clip does not change the skill, switch the correct meaning or create a new language fact.

## Candidate lesson for review

[03 · Семья и друзья](../Content/SlovoRegister.md#03--семья-и-друзья) contains five nouns in the same lesson without number or punctuation cues. Related meanings make it useful for testing alternatives. Relatedness also increases the need to inspect ambiguity. The [credits](../../ASLearner/Resources/Maya/MayaCredits.txt) identify Maya revision 6 and the original Slovo training takes. The [digests](../Content/Maya.sha256) identify the study files only. Their rendered titles can reveal the answer.

| ID | Study label and take | Possible option set, form 1 | Reviewer focus |
| --- | --- | --- | --- |
| A | Семья · 516-b | A B C E | Check collective meaning against individual relatives. |
| B | Мать · 901-a | A B C D | Treat Мама as a potential equivalent. Never offer it as wrong for Мать. |
| C | Отец · 521-b | B C D E | Check equivalents such as Папа and the distinction from B. |
| D | Ребёнок · 604-b | A B D E | Check the intended scope against age and kinship readings. |
| E | Друг · 630-a | A C D E | Check whether the example and alternatives isolate the intended relationship. |

**Example for editorial review.** A hypothetical unlabelled B2 plays. The neutral prompt is “Что означает этот жест?” The choices could be “Отец”, “Ребёнок”, “Семья”, “Мать”. If the learner chooses “Отец”, lock the response. Only after review and approval could the tutor show “Ваш ответ — Отец. Верный ответ — Мать.” Follow with B's approved explanation and replay. The suggested wording is illustrative Russian app copy. B2 and a vetted explanation do not yet exist. Update B alone if B was answered independently and all three slots are complete, even if C was the selected alternative. Seeing C as one of four options is different from being taught C's answer.

### Review packet and failure rules

The [five candidate rows](../Content/ReceptiveCandidates.csv) are review requests. Each `draft1` groups a proposed key and four option sets. Taking one shared column for the whole session **fails the shortcut check** below. Keep that construction as a negative test only. The existing register lists 50 studies awaiting review. **Zero eligible teaching items and zero reserved probes** are recorded for this pilot. Do not load the CSV into the app.

1. **Pin the assets.** For every teaching clip record the sign, lesson, source take and revision, derived file digest, frame range, export version and permitted use. Prepare a neutral export from the source project. Inspect every frame for burned-in text, filenames, cropping of hands or face, marks identifying the answer and accidental prior content. Compare motion, orientation, facial information and timing with the source. A renamed study GIF is insufficient.
2. **Review the whole family.** Record one precise meaning, acceptable variants and synonyms, excluded interpretations, each clip, prompt, option set and a short explanation. A qualified RSL reviewer checks every combination against the source and actual render. Record scope, revision, date, decision and a non-personal reference to the review. Track rights for practice and evaluation separately. Apply the [content handoff](KAN-23.md#review-handoff). Pending, rejected, expired or inconsistent decisions exclude the affected material. A model cannot overturn a veto.
3. **Check the alternatives.** Compare every option with the intended sense, accepted variants and its peers. A synonym, second defensible reading, duplicate, conspicuous wording cue or unapproved option blocks that form. A reviewed label-to-description task does not approve the reverse direction. Do not invent replacements or borrow from another lesson.
4. **Check the bundle.** Each option column gives unordered sets for one form. Each includes its own key and three other labels. Across the four forms each key omits each other label once. Vary answer positions and neutral prompts independently of sign identity and model mode. Use distinct prompts within a triple, such as “Что означает этот жест?”, “Какое значение у жеста?” and “Выберите значение жеста”. Review all wording before use.
5. **Try to solve it without video.** Hide the clip and look for shortcuts through option omissions, prompt assignment, position, speaking order, earlier feedback and the planner's predictable sequence. Reject learnable shortcuts. Redesign the combinations or expand the reviewed pool and rerun the audit. If only four meanings remain permissible, there is only one possible four-option set. Three distinct sets then become impossible.
6. **Reserve transfer separately.** Before teaching exposure, identify independent permitted source takes and record their lineage and review in a restricted evaluation register. Exclude derivatives of any teaching or study source, including crops and different encodings. Keep probe media, identifiers and answer sets out of lessons, dictionary, model context, feedback, logs and bundled training resources. Use independently assembled alternatives and defer feedback. Check signer separation for claims about a new signer. A new Maya render of familiar movement cannot establish that claim. Follow the [evaluation plan](../Backlog/LearningAgents.md#evidence-before-rollout).

### A shortcut that survived the structural checks

The four shared columns pass all 40 unordered triple checks for distinct option sets. Yet a learner who knows the matrix could solve the last two questions without watching either clip. Suppose the first answer is A and D is absent. Only column 1 has this combination. If E is absent on the next question, the key is B. The first explanation has effectively unlocked the entire form.

**Replay.** Enumerate every ordered triple of different keys from A–E. For each legal assignment and each slot, group possible current keys by the ordered previous keys revealed by feedback and all omissions visible up to that slot. A group containing only one key gives a certain answer without video. Assume the learner knows the matrix but cannot see the session seed, future questions or the planner's internal state.

| Assignment rule | Ordered combinations | Possible first keys | Possible second keys | Possible third keys |
| --- | ---: | ---: | ---: | ---: |
| One shared column, four choices per triple | 240 | 4 | 1 | 1 |
| Choose a set per item, distinct omissions, 32 choices per triple | 1,920 | 4 | 3–4 | 2–3 |

**Candidate revision for review.** For each of the 60 ordered triples enumerate three distinct omitted labels, each different from its slot's correct key. This leaves 32 assignments when all 20 sets are available. Draw uniformly from the approved joint assignments using a fresh local seed, then freeze the draw across model comparisons and save retries. Never reveal or persist the seed in learner history. Do not bind questions to a common column.

This removes the exact omission shortcut under the stated assumptions. Elimination can still improve guessing. Learners who predict the catalogue order or recall the planner's earlier choices have additional information. Repeat the check with realistic histories, renderings and accessibility output, and again after any reviewer exclusion. A reduced pool may reintroduce a unique answer. Block a leaking plan. No combination here establishes RSL validity, independent mastery or a learner benefit.

## Interaction contract for design handoff

Proposed states for [KAN-122](https://tverpokhdeb.atlassian.net/browse/KAN-122). Reuse appropriate playback controls from [Maya](../../ASLearner/Features/Maya/MayaAnimation.swift). The [study card](../../ASLearner/Features/Maya/MayaStudyCard.swift) shows the label and the [current quiz](../../ASLearner/Features/Quiz/QuizView.swift) exposes multiple prompts. Neither can be used intact.

| State | Visible actions and guard |
| --- | --- |
| Completed lesson | Offer “Повторить три жеста” and “Без камеры и оценки”. Explain recurrence without previewing the selected signs. Preserve the course route and a way back. |
| Preparing | Show progress and Close. If no valid triple exists, offer study, retry or exit. No timed quiz, hidden download or camera request. |
| Playing | One neutral ordinal, one clip, four wrapping options. Clear prior frames on attempt, slot, variant or revision change. Keep choices disabled until one full playback in this proposal. Allow pause, replay and speed changes without loss of independence. With Reduce Motion start paused even after retry. |
| Inaccessible or failed clip | Retry the same stimulus, open accessible study or exit without penalty. Keep labels and cues out of the visual question's accessibility tree. Name controls and choices, hide previous and future items, preserve focus order. Text study remains available without claiming a visual response. |
| Locked choice | Reveal selection, reviewed key and explanation. Move focus to the result. For `revisit`, Maya may say “Этот жест вернулся из-за прошлой ошибки.” Allow replay and Next. Defer cross-sign comparisons until the end. A pre-revealed answer makes the affected slot assisted. Block known leakage before starting. |
| Saving | Freeze the three first responses. On failure offer “Повторить сохранение” or discard. Closing an unfinished batch has no result. No course grade, XP, badge, streak, unlock or camera change. |
| Summary | Example with one assisted response — “Без подсказки верно 1 из 2. С подсказкой — 1.” When all answers were assisted, use “Повторение с подсказками” without a fraction. Offer approved comparisons, review or return. |

Open work includes the KAN-95 handoff, agreed low- and high-fidelity frames and transitions, a small phone with large Dynamic Type, VoiceOver, Reduce Motion, retry and cancellation on device. This document supplies the exercise and evidence constraints for that work.
