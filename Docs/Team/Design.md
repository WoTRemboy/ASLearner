# UI and UX design guide

The orchestrator assigns `ui_ux_designer` to learner-facing changes. The product owner decides scope and learning policy. UX owns the assigned screens and functional components. Art owns the assigned identity and illustration masters. The iOS engineer owns the SwiftUI change. QA checks the result and a separate reviewer checks the integrated work.

## Working across teams

- Keep the existing Jira lead accountable. For the identity epic E09, `ui_ux_designer` coordinates the design outcome. The orchestrator assigns the actual edits to the specialist with the matching scope. See the [handoff example](Coordination.md#example--the-teaching-mascot).
- `art_director` owns brand choices and identity masters. `illustrator` works on assigned pose and illustration components. UX places approved instances in lesson layouts. `ux_prototyper` edits dedicated flows and takes over a shared frame only after the current writer releases it. Agree on one owner for library publishing, shared variables and styles.
- Reserve each shared component, frame or section by the same agreed key across teams. Check the actual Figma revision before writing. A new master requires affected consumers to check their instances. Exchange private node references directly. Keep the local inbox free of private links.
- Distinguish expressive poses from teaching examples. `learning_researcher` tracks reference versions and review evidence. Only a qualified RSL reviewer can validate a demonstration. Until then, mark it as a draft and retain the approved reference.

## Design references

Use the private ASLearner design file in the authorised Figma workspace. For this checkout, read `Docs/Team/Design.local.md` if it exists. This optional, ignored file holds the working file URL and links to individual nodes. For a new checkout, get the current links privately from the orchestrator. The separate reference file is read-only and illustrates how to organise the work. Keep private links and personal details out of commits, issues and public pull requests.

| Reference area | ASLearner location | What to maintain |
| --- | --- | --- |
| Identity | Visual guide | Product name, typography, semantic colours, controls and approved gesture assets |
| Frames | Lo-Fi and Hi-Fi | The same row and column identify one state in both sections. Keep proposals separate from the shipped route. |
| Analytics | Brief, jobs, journey and funnel | Distinguish hypotheses, measurements and decisions. Use observable tasks and explicit denominators. |
| Competitors | Product comparisons | Cite dated sources. Label inferred journeys. Keep language-specific evidence separate. |
| Schemes | Learner flow | Show entry points, decisions, exits, cancellation and recovery. Team organisation belongs in chat. |

The final three areas share one page to fit the three-page Starter workspace. Check which file and section are active before writing. Reuse existing components. Preserve user edits and the original reference file.

## Reference fidelity

- Use the app as the source of truth for current screens. The first reference is the iPhone 17 Pro simulator on iOS 26.5, 402 × 874 points, light appearance and Russian copy. The installed 0.0.2 (3) build and the integrated 0.0.2 (5) build have the same app sources. The Settings example shows the captured build number.
- Use Apple's iOS and iPadOS 26 UI Kit for system chrome and SF Pro and SF Pro Rounded for text. Use linked Lucide symbol instances from Identity for app icons, including the tab bar, onboarding and feedback. Keep the four bundled gesture diagrams and the native status indicators. Match measured positions, wrapping, safe areas and hierarchy. Preserve the name Signa in the UI.
- The owner requested a Figma-only material adjustment. Use light fills for app cards and controls. Keep Liquid Glass on the native tab bar. This choice does not authorise changes to SwiftUI.
- For the 402-point reference, check a 95-point tab bar component with a 62-point visible background at y = 791 and a 54-point selection. The collapsed dictionary search uses a 48-point background. Retain the intrinsic size of the original label and symbol slots when substituting localised content. Hiding these layers in Auto Layout previously collapsed the background to 33 points.
- Record which states were observed and which were constructed. Permission variants, simulated camera feedback, additional content variants and the proposed skip flow need validation on a real device or against a future build as appropriate. Keep actual learner images and recordings out of Figma.
- Preserve editable hierarchy and text. Use screenshots for comparison. Check the same device, appearance, language and data on both sides before claiming a match.

The screen key separates 64 prototype states, two proposed states and seven legacy views. Each has a Lo-Fi and a Hi-Fi frame. Treat the legacy section as a source inventory. Those routes are outside the active tab hierarchy.

## When to involve design

1. For assessment, trace the current route and read the [functional](../Requirements/Functional.md) and [non-functional](../Requirements/NonFunctional.md) criteria. Report findings without edits unless the owner requested design changes.
2. For a new interaction, agree on an observable outcome and acceptance IDs. Produce a paired layout and visual frame for each changed state. For a cosmetic change, update just the affected visual frames. Reuse unchanged designs. Internal-only work can proceed without mockups.
3. Update the UX flow when navigation, decisions, permissions, errors, retries or rewards change. Include the negative and cancellation paths. Separate current behaviour from the proposed solution.
4. Privately hand off the ticket and requirement IDs, revision, node links, transitions, copy, components, open decisions and device checks to the orchestrator before implementation. Keep documentation and design annotations in English and UI copy localised.
5. Compare against the build after implementation. Check wrapping, focus order, Dynamic Type, reduced motion, contrast, non-colour state cues and camera interruption. Report checks performed, differences and remaining device-only checks. Never mark a proposed screen as delivered solely because it exists in Figma.

## Example handoff for skipped practice

The current manual override appears in frame `05.08`. The proposed confirmation in `09.01` and skipped outcome in `09.02` illustrate FR-10 and FR-11 in [PRACTICE-01](PRACTICE-01.md).

Confirmation ends the attempt and unlocks the next eligible step with zero XP. Recognition, completed count, streaks and badges stay unchanged. Cancellation returns to practice. Ignore late callbacks. An accepted retry grants its first reward once. Keep quiz scoring independent. QA should test each transition with fresh and returning profiles.
