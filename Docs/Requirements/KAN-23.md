# KAN-23 · Starter vocabulary review register

[US01](../Backlog/Items.md#us01) · [D1](README.md) · [FR-05](Functional.md) · [NFR-10](NonFunctional.md)

## KAN-29 · Inventory v2 · Active course

The [Slovo register](../Content/SlovoRegister.md) covers all 50 provisional examples in the [ten current lessons](../Content/Maya.md). At `e915a16` every class has a distinct stable ID, a credited training clip, a Maya v6 study and a Russian observation cue. The [host tests](../../ASLearnerTests/StarterReviewTests.swift) verify the lesson order, shared examples and empty approved set. The 17 December inventory check matched all 50 GIF digests, exact credited takes and both local source recordings per class against the private production records. No recordings are stored here.

Keep rehearsal optional and ungraded. The owner deferred qualified review until the full set can be assessed together. Neither a matching file nor an older entry with the same label establishes a meaning, variant or grading rule. Use the [handoff](#review-handoff) for each new decision.

## KAN-29 · Inventory v1

**Historical snapshot.** The ten former entries survive in [test fixtures](../../ASLearnerTests/Fixtures/PrototypeGestures.swift). Their review states do not carry over to Slovo.

**Owner decision, 16 December 2026.** Continue development with the entire v1 set treated as provisionally correct in the prototype. Review the assembled material with a qualified RSL reviewer later. Leave the current prototype lessons, camera experiments and scoring unchanged. The filter below is for publication and is separate from the live prototype path. The [host regression test](../../ASLearnerTests/StarterReviewTests.swift) checks that distinction.

**Pending qualified review.** Ten prototype candidates, four static diagrams, zero reviewed references and zero validated assessment methods. The Russian labels below are lookup keys for the existing interface. Every movement is a claim in the prototype copy for a reviewer to check. No row establishes an RSL meaning, accepted form or assessment target.

All rows use the [prototype catalogue](https://github.com/WoTRemboy/ASLearner/blob/c2089fa05be5cdc9b88b4f240e05fbee33639597/ASLearner/Resources/GestureRepository.swift) and [diagram directory](https://github.com/WoTRemboy/ASLearner/tree/c2089fa05be5cdc9b88b4f240e05fbee33639597/ASLearner/Assets.xcassets/Images/GestureSchemes) at commit `c2089fa05be5cdc9b88b4f240e05fbee33639597` as their source. Each diagram name resolves to `GestureScheme<Name>.imageset/GestureScheme<Name>.png`. “Missing” means no corresponding reference diagram in that directory. All ten lack a reviewed motion recording. The shared v1 identifies this inventory snapshot. A reviewed entry needs a separate immutable source revision.

| Gesture ID | Candidate meaning | Movement to check against an independent source | Diagram | Accepted variants | Review | Assessment |
| --- | --- | --- | --- | --- | --- | --- |
| `yes` | Да | Fist oscillation and orientation | Yes | Unknown | Pending | None |
| `no` | Нет | Two finger closures and repetition count | No | Unknown | Pending | None |
| `hello` | Привет | Starting location and outward arc | Hello | Unknown | Pending | None |
| `thankYou` | Спасибо | Chin contact, outward travel and palm orientation | ThankYou | Unknown | Pending | None |
| `please` | Пожалуйста | Circular movement and chest location | Missing | Unknown | Pending | None |
| `help` | Помощь | Support hand and simultaneous upward movement | Missing | Unknown | Pending | None |
| `good` | Хорошо | Movement from mouth toward the other hand | Missing | Unknown | Pending | None |
| `bad` | Плохо | Movement from mouth and palm rotation | Missing | Unknown | Pending | None |
| `iLoveYou` | Я люблю тебя | Handshape only in copy. Verify language, meaning and any required motion | Missing | Unknown | Pending | None |
| `learn` | Учиться | Two hands and path from palm to forehead | Missing | Unknown | Pending | None |

## Review handoff

1. A qualified RSL reviewer checks each meaning in context and records a citable reference, exact revision, accepted variants (including a single accepted form where applicable), required motion, hand count, facial cues and regional limits. Record approval or rejection, date and an evidence reference. Keep private recordings and personal details outside Git.
2. Product and the reviewer agree on the starter set. A change to the reference, variants or expected performance needs a new revision. Missing, disputed and rejected entries stay unpublished.
3. Models and QA link a separate validation report for that item, reference revision, required evidence and deployed assessor version. Record supported variants and limitations. A missing capability, a pose for a movement, or a report for another version leaves the example available for optional rehearsal only. The [current one-hand configuration](../../ASLearner/Services/GestureRecognition/GestureRecognitionConfiguration.swift) and [class aliases](../../ASLearner/Services/GestureRecognition/GestureRecognitionResultMapper.swift) provide no such validation.

## KAN-30 · Publication rules

The [domain filter](../../Packages/ASLearnerKit/Sources/LearningDomain/SignReview.swift) preserves the requested order. [Fixtures](../../Packages/ASLearnerKit/Tests/LearningDomainTests/SignReviewTests.swift) use synthetic references and assessor versions.

| Evidence | Published lesson | Automatic assessment |
| --- | --- | --- |
| Missing, ambiguous, pending, rejected or incomplete reference | Hidden | None |
| Approved reference, no matching validation | Optional rehearsal | No recognition reward or completion requirement |
| Approved reference and matching, validated, available assessor | Eligible for assessment | Subject to the normal attempt and evidence checks |

Publication eligibility by itself never awards XP, marks a sign learned or completes a step. An empty reviewed list must stay empty. The demo catalogue is excluded from this evidence set.
