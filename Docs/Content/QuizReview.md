# KAN-54 · Review the beginner quiz candidates

**50 proposed items · 10 lessons · 0 language or quiz approvals**

The [review tool](../../Tools/Quiz/Review.swift) pairs the current label with its verbatim movement cue and three other cues in the same lesson. The [Slovo register](SlovoRegister.md) identifies the Maya take and the training source. Each group of five omits a different neighbour per question to keep choice sets distinct. Hints ask for an observation. Every proposed choice, hint and alternate prompt still needs human review.

## Prepare a private copy

Run from the repository root on macOS with Xcode selected. Use a fresh directory outside the checkout and keep reviewer material private.

```sh
workspace=$(mktemp -d)
bash Tools/Quiz/review.sh "$workspace/review"
bash Tools/Quiz/review.sh "$workspace/replay"
diff -qr "$workspace/review" "$workspace/replay"
```

The [script](../../Tools/Quiz/review.sh) verifies the register, credits, digest list and all 50 GIFs before compiling the current catalogue, JSON decoder and quiz generator. It checks that each lesson still has five matching pending rows. After a source change, reconcile the register, references and pins before preparing a new worksheet. Revisit every row using a changed example, including alternatives.

## Review each row in Review.csv

1. Follow the [language handoff](../Requirements/KAN-23.md#review-handoff). Compare the credited recording with its Maya take, label and cue. Record variants and ambiguities separately. Keep an unresolved decision pending.
2. Review both prompts and the hint. Check that exactly one answer is supported, and that no alternative describes an acceptable variant. The three alternative IDs follow the column order. Inspect literal analogies to a key or book and written counts that could reveal the answer. The copy flags cover the affected lessons, including distractors.
3. Record the language decision and the separate quiz decision with reasons and a versioned evidence reference. Keep personal information outside the worksheet. A reviewer can request changes or reject an item. Keep rejected, disputed and incomplete items ineligible.
4. No CSV is imported by the app. Future publication requires separate reviewed inputs and the [host checks](../Requirements/KAN-43.md#source-boundary). The live lessons remain ungraded.

## Compare the 15 flagged questions in CopyProposals.csv

Join each proposal to `Review.csv` by lesson, sign ID and take. Both decisions start pending. Each prompt asks about the specific example. A single neutral hint is shared by all rows. The worksheet shows the original key beside a proposed description. The three distractors use the same revised wording as their own proposed keys, in the original alternative ID order.

| Lesson | Editorial change | Review focus |
| --- | --- | --- |
| Дома | Remove the key analogy and verbs that echo «Открыть» or «Закрыть». | Check the direction of travel, the relative positions of the hands and the sequence of actions. |
| В школе | Remove the book and page comparison from every occurrence. | Check that the remaining description distinguishes hand shape, orientation and repetition. |
| Счёт до пяти | Remove written answers from the options and retain observable finger positions. | Compare the thumb and finger positions across all choices. Check that no shortened cue also fits another number. |

The tool checks exact take coverage, distinct choices, digits and selected Russian word stems in hints and options. Those checks cannot establish that the descriptions are equivalent or unambiguous. Verify each proposed key and its three alternatives against the pinned examples and any accepted variants. Record a separate decision with evidence. A changed cue would need a new source revision and another quiz review. The proposals remain outside the original 450 checks and the app.

## Read Fixtures.csv

Each row identifies a question, a deterministic input, the selected source, a validation outcome and any fallback reason. The isolated tool supplies in-memory test references marked unreviewed, with only the exact cue as a test variant. It never issues a language decision or writes an approval. Empty history keeps comparisons in lesson order.

The expected 450 checks cover 50 alternate drafts with reversed options, 50 template results with the runtime unavailable and 350 rejected replies across seven cases. These include empty output, broken JSON, a changed key, a misleading hint, a repeated choice, a second copy of the key and a negated question. The tool checks the exact source, reason, prompt, key, choices and hint on every result. It also checks for five distinct prompts per lesson. A mismatch fails the run.

## Read ProposalFixtures.csv

Match each row to `CopyProposals.csv` by lesson and sign. This separate run uses the revised key, all three revised alternatives and the neutral hint in isolated test references. It repeats the nine decoder and validator cases above for each of the 15 items. A tenth case (`editorial`) sends the proposed question verbatim. The current validator permits only the template and its predefined alternate. The proposed third wording must trigger `wording` fallback, preserving the revised options and hint under the template prompt.

Expect 150 checks across three lessons. There are 15 accepted alternate drafts, 15 runtime bypasses and 120 rejected replies, including 15 editorial prompts. A rejection tests the current wording policy. It does not decide whether the Russian wording is suitable.

The fixtures measure software behaviour only. Semantic equivalence, genuine model output, device latency and the learner experience remain unverified.
