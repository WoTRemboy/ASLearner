# KAN-86 · Camera hint layout study

[LAYOUT-01](../Backlog/Items.md#layout-01) · [Practice layout evaluation](../MigrationPlan.md#practice-layout-evaluation) · [NFR-14 and NFR-15](../Requirements/NonFunctional.md)

**Status** · Prepared for a moderated dry run. No participant results or layout preference are established. The fixture measures usability of a simulated exercise. It cannot establish physical hand visibility, RSL accuracy, recognition, or independent learning.

## AC1 · Set up and run one pair

Open [the local study](../../Tools/Research/index.html) in a modern desktop browser with JavaScript. Keep its relative files, the [476-a example](../../ASLearner/Resources/Maya/476-a.gif), [credits](../../ASLearner/Resources/Maya/MayaCredits.txt) and [licence](../../ASLearner/Resources/Maya/Slovo-license-ru.pdf) together. No server or camera is needed. Use a desktop with space for the observer controls alongside the study. Avoid scrolling the learner's controls out of view on a phone. Use an external keyboard for the stop cue if needed.

- **Dry run** opens an operator simulation without a participant or consent assertion. The banner and the record identify synthetic data. Exclude these records from analysis. Clearing a dry run preserves the participant order.
- Use the same device class, browser, viewport, text setting and script for both attempts. Record actual fixture dimensions in CSS pixels. Select the first assigned order, then alternate AB and BA across participants, including early exits. Clearing a participant pair reverses the order. Restore the next order manually after a reload.
- Explain the in-memory record and invite voluntary participation. The learner can decline before opening or delete the record at any time. Use no names, recording, video, audio or identifying notes. Obtain separate permission before retaining any data outside the tab. Do not put participant records in the repository.
- Keep optional replay consistent. Both trials start with the example hidden. The record lists the phase of each explicit toggle. Different toggle sequences exclude the pair. Manually check exposure duration and availability as the tool does not measure either. The source is the same draft Maya 6 demonstration of **Привет!**, slovo-476, and the cue from [GestureRepository](../../ASLearner/Resources/GestureRepository.swift). The GIF starts only on request and can be hidden. No model or proficiency score runs.
- After Start, use **Resize fixture** once. After the new size settles for 250 ms, inspect text against the marked hand target and the reference separately. Record Covered, Clear or Unobserved. Scroll to inspect both if needed, keeping the same procedure for A and B. An unseen or absent target stays unobserved. Changing size clears the previous observation and keeps the attempt running.
- Before the session, agree on a signal the participant perceives, such as a neutral «Стоп» card or a spoken cue. Do not point to the control. Keep the signal and its planned delay after Start identical for both attempts. Mark it simultaneously using the observer button or Shift + S. If the agreed conditions diverge, mark the pair incomplete. Allow the learner to find Stop independently. Repeat for the second layout. Avoid giving time feedback between trials.

[Current practice](../../ASLearner/Features/Maya/MayaRehearsal.swift) shows a live preview only when started, a reference up to 300 pt before Start or 200 pt while active, then the cue. This fixture uses a fixed 4:3 placeholder from instruction opening, a 200 CSS px maximum reference, a Help disclosure, opt-in playback, a separate observer panel and resize control. The hint appears over the bottom of the placeholder in A and in a separate strip below it in B. Both reserve the same strip to preserve reference and control positions. Any other change to positions or controls makes this a whole-layout comparison.

## Transitions and recovery

| Event | Expected state and record |
| --- | --- |
| Consent and open task | New random pair and attempt IDs. Instruction opens at zero elapsed time. |
| First Start | Capture the current fixture dimensions and preparation latency. Change action to Stop. |
| Help | Open the same instructions. Only openings while active count. Closing and scrolling leave the attempt active. |
| Observer cue | Keep the first active cue only. |
| Stop | Capture final dimensions and end timing immediately, even during resize. Offer the next instruction or show the record. |
| Close | Report cancellation separately. No continuation of that pair. |
| Hidden tab, missing image or observer interruption | Mark the current trial incomplete. Start a fresh pair if appropriate. |
| Delete data or leave page | Discard the in-memory record. No resume, XP or app state changes. |

## AC2 · Interpret the record

The fixture records dimensions at instruction opening (`size`), Start (`startSize`) and Stop (`stopSize`). Exclude a pair if the opening dimensions differ from Start, if any resize is observed during preparation even when reversed, or if the two trials have different Start or Stop sizes. A resize during practice immediately clears the old flags. Only after 250 ms at the new dimensions can the observer enter new flags. If Stop precedes that point, the record still includes the actual final dimensions. Both overlap flags remain unknown.

Compare only trials with matching example toggle phases. Each time is a monotonic elapsed millisecond offset within one attempt. Compare **B minus A** within completed pairs of equal initial and final dimensions. Record unmatched or interrupted pairs and missing observations separately. Retain the order to examine learning effects. Preparation ends on Start. Help counts are the lengths of the help event arrays. Stop discovery runs from cue to Stop. Early Stop leaves discovery unknown. Each overlap flag contributes 1 for covered or 0 for clear. Unknown input leaves that difference null. Do not average missing values as zero.

Run `node --test Tools/Research/study.test.js` and `node --check Tools/Research/layout.js` from the repository root. These fixtures exercise the protocol and local references. Before participant use, verify both orders, focus order, scrolling and Stop reachability at 100%, 150% and 200% text, reduced motion, resize and VoiceOver on the selected host. Repeat with a real opt-in preview on the [approved device matrix](KAN-78.md) before drawing physical visibility conclusions.

## Synthetic layout checks before a study

Run `xcrun swift -swift-version 6 Tools/Research/LayoutCheck.swift` from the repository root on macOS with Xcode. The test renders the isolated exercise card in an offscreen WebKit view. It uses the study stylesheet and an inert reference slot. It does not start a trial, open the camera, play a recording or collect participant data.

The test compares A and B at 320 × 568 and 402 × 874 CSS pixels with text at 100%, 150% and 200%. It checks hint placement, horizontal fit, minimum target size, the fixed Stop control and equal positions for the reference and controls across each pair. The scroll region can be taller than the visible area. Manually check that a learner can reach and understand the content.

On Xcode 27.3, all 12 configurations passed these checks. The overlay intersected the **simulated hand target** in six of six A layouts and zero of six B layouts. Neither variant overlapped the reference slot. This is a property of the fixed target geometry. Do not count it as an observation of a person's hands or a preference for a layout. No participant trials were included.
