# KAN-79 · Practice accessibility

[QA-02](../Backlog/Items.md#qa-02) · [NFR-14 and NFR-15](../Requirements/NonFunctional.md) · [Prior checks](KAN-79-Accessibility.md)

## Scope

The comparison starts at `81b2fe6` (build 66). Tests use Xcode 27.3 (27C47), arm64 simulators on iOS 27.3, Russian app text, the app's light appearance and the bundled lesson material. The three routes use iPhone 17 Pro and iPad Pro 13-inch (M5) at default text size and folded iPhone Duo at Accessibility XXXL (AX5). Separate AX5 checks cover the timer, library and settings. The tests use dedicated simulators with camera access deferred. No clip, course order, memory policy or grading rule changed.

## Contrast and type

A dark glyph sits over the existing glass marker. The lesson arrow and the progress fill use opaque teal. One progress view draws the module, section and exercise bars. The outline keeps the empty track visible. These samples compare flat interior foreground pixels with nearby backgrounds using relative luminance in sRGB. Coordinates start at the top left in screenshot pixels. The threshold for these essential graphics is 3:1.

| Sample | Before | After | Foreground and background, after |
| --- | ---: | ---: | --- |
| iPhone course, current step | 2.26 | 6.03 | (360,768) and (352,768) |
| iPhone course, locked step | 2.69 | 8.84 | (840,1200) and (828,1200) |
| iPad start, current step | 2.27 | 6.02 | (437,266) and (429,266) |
| iPad start, locked step | 2.69 | 8.71 | (760,555) and (748,555) |
| iPad lesson, forward arrow | 2.62 | 6.80 | (1516,2634) and (1500,2634) |
| iPad lesson, full bar vs empty track | 1.51–2.16 | 5.45–5.64 | y 216, x 58 through 2005 in Result and Example |
| Duo question, filled vs unfilled progress | 1.80 | 5.54 | (222,655) and (666,655) |

The earlier iPad arrow sample used (1502,2619) and (1486,2619). Only the straight portion of the horizontal progress line was compared. Background variation, animation and antialiasing can change individual pixel values. These measurements cannot establish the minimum contrast of every frame. The pale decorative palette remains in backgrounds.

The timer uses a rounded, monospaced-digit large title. A vertical fallback places it above the controls when the row cannot fit. The speed control can move to its own row. The course passes its actual text category into the Maya menu so toolbar metrics cannot force a small title onto a narrow display. The page and status in the album wrap and form one accessible element with a minimum height of 44 points. Hosted tests exercise 320, 402, 466 and 728 point widths and representative light colour pairs.

## Format checks

Each test launches the ordinary UI, navigates through the course or map, samples the prompt with the VoiceOver service and advances into a second state. Accessibility audits attach a screenshot and all findings for each observed state. Target size, labels, traits and detection errors fail the test. Contrast, type and text clipping are retained for visual review. UI actions between speech samples use XCTest with the service off.

| Method suffix | Russian format | Assertions beyond navigation |
| --- | --- | --- |
| Study | Карточки | No advance before watching. Read the advance action, request repetition and check the next step. |
| Notice | Заметьте деталь | Reveal three details after playback, hear an option and hear feedback. |
| Contrast | Найдите отличие | Two named clips. Check selected and watched states and require both before revealing the comparison. |
| Order | В фокусе | Lesson one supplies an observation. Check all three cues at AX5, watch the example and reach the summary. |
| OrderInteractive | По шагам | Open lesson five through the map. Pick, undo and reorder three parts. Verify ordinal labels, disabled and selected states and spoken mismatch. Check speed, replay and explicit advance. Check speed, replay and explicit advance. Check speed, replay and explicit advance. |
| Meaning | Значение жеста | Anonymous player. Exercise retry, exit cancellation, four options and feedback. |
| Reverse | Найдите жест | Four numbered clips. Require all four, return to the first and choose it explicitly. |
| Pairs | Соберите пары | Watch three clips, assign and unassign a match. Check assigned labels, selected state and verification gating. |
| Description | Выберите описание | Three text options immediately available without a question video. Read a choice and feedback. |
| Album | Альбом Майи | Current and future page states conceal their words. Reveal the current page after the response. |
| Recall | Слово по памяти | Anonymous playback, explicit reveal and an ungraded self-assessment. |
| Produce | Попробуйте сами | No initial video. Reveal the example, view it and then self-assess. |
| Check | Три жеста | Record three doubts. Keep each receipt neutral until the summary. Hear the doubt count and open and return from the first review. |

Order has two behaviours in the same format. The 13 cases cover 12 formats. A successful test describes a sampled path. The data cannot measure a learner's sign recognition or validate RSL content.

## Observations

The most recent completed run of each method on each model supplies one result. Earlier failures remain separate. The checks used successive local builds based on `81b2fe6`. The final app code is at `0774c7b`. Repeats targeted the changed routes. The three-device matrix combines these runs. It does not represent three uninterrupted lessons or a single build run.

- **Format coverage passed.** All 39 method and device pairs passed with 108 VoiceOver samples and 111 audited states. The Duo checks include a separate utterance for each of three observation cues. The checks for missing descriptions, traits, hit areas and detection reported no outstanding failures on these paths.
- **Switching clips passed.** Separately, `testClipSwitchVoice` ran with standard text on all three models. The service stayed on between touching watched clip 1, moving forward to clip 2, double-tapping and moving back. The second clip stayed selected and its unviewed status was spoken. Returning to the first clip preserved its viewed status. Reveal and selection actions only appear after the required playback. The question player uses a neutral label when the sign is the answer.
- **Replay passed.** After a system audit an attempted speed change on iPhone previously opened the summary. Video feedback now scrolls the action with the player in a single column. Wide split layouts can pin the action in the other column. The updated lesson-five test checks the playback and speed frames, changes to half speed, observes pause and playback completion, and reaches the summary only after explicitly advancing. A short clip can finish before the first delayed XCTest poll, so the check also queries the pause state immediately.
- **Text and layout samples passed.** The timer grew, left both controls reachable and allowed the next step. The library, profile, settings and speed checks ran at AX5. Secondary answer buttons now apply the shadow only to the background, avoiding a second copy of the text. A VoiceOver region that measured 18 points for an album page now spans at least 44 points.
- **Visual audit remains partial.** The matrix retained 197 contrast, 48 clipping and 0 Dynamic Type reports. Counts include repeated elements and observations after scrolling. Of the contrast reports, 16 supplied no labelled frame and 14 had a frame partially outside the screenshot. Local inspection of representative text, the before and after graphics above, and comparison of screenshots with accessible labels supplement those reports. 41 clipping observations matched the whole normalized label in their reported region. Scrolling and hyphenation required separate review for the remaining observations. Region sampling locates candidate colours for inspection and cannot certify every foreground pixel or screen size. Outside this matrix, iPad start produced four unassigned Dynamic Type reports and iPhone profile produced two for the lesson statistic. The AX5 capture shows the larger title and count stacked in full. The iPad reports remain unattributed.
- **Build and regression checks passed.** The Release simulator build passed `Tools/MayaPractice/verify_product.py`. The hosted Debug suite passed 186 tests and the separate ASLearnerKit package passed 54. The ordinary runner without `SIGNA_AX_CHECKS` passed `testLessonAndReturn` and `testThreeNeutralAnswersRevealTheReviewBeforeRewards` with the full step heading.

**QA-02 AC1 and AC2 remain partially verified.** Only the practice paths above and targeted adjacent screens were sampled. A full learner session using VoiceOver gestures throughout, real camera framing, rotation during capture, all text sizes and live window resizing on hardware remain unverified here. The service returns utterance text. It does not measure human comprehension or the sound of pronunciation.

## Reproduction

Use the [simulator runner recipe](KAN-79-Accessibility.md#reproduce) with `testFormat` followed by a suffix in the table. For example, the selection for the interactive sequence is `-only-testing:MayaHostChecks/AccessibilityUITests/testFormatOrderInteractive`. For the Duo run, replace the quoted simulator name in the recipe with `"Signa KAN-79 AX $MODEL $METHOD duo"`. The trailing space and word `duo` select AX5 for the format checks. Keep the original simulator name for the iPhone and iPad. VoiceOver must initially be off. The runner enables and disables the service between samples and disables it in teardown. Start from a fresh Release install per batch. Every test relaunches the app. Separate the tests that require first launch. Use `testLargeTimer`, `testLargeLibrary`, `testLesson`, `testInventory` and `testLargestText` for additional layout checks.

Run `testClipSwitchVoice` separately for the continuous switch. For the existing lesson and neutral review checks use a new simulator named with the prefix `KAN-122 M12 QA `, omit `SWIFT_ACTIVE_COMPILATION_CONDITIONS=SIGNA_AX_CHECKS` and select the `MayaHostUITests` class. Never run these setup flows against a personal profile.
