# Native 81: measured failures and focused continuation

Source `d2e2ffb978d526daa978c04b40b0559642c69052`, run `52689827332`, job `163063804942`. Xcode 26.6, iOS/watchOS 26.5, free Intel runner. The run completed with failed native checks; signing and upload did not run. There is no installable build 81.

## Newly completed evidence

Watch Library save/resume/Finish/statistics passed (654 seconds), and deferred save/resume/exhaustion passed (510 seconds). Watch sustained Study completed six alternating immediate answers and the correct 3/3 results before the review control failed. The failed sustained case is not counted as a pass. The prior iPhone 32-answer case, exams, Classic/statistics and iPad home checks remain subject to immutable source/toolchain/log verification.

Compact artifact `18223040295` was recovered, including real screenshots, accessibility trees and transition logs. This avoids the missing-image limitation of native 80.

## Failures and changes

- Watch review remained Collapsed after its activation. The screenshot shows a native capsule behind the custom review card. The review now uses a plain Watch button with a full rectangular hit region; the test requires Expanded after one activation. The results Done label now contains its minimum 44-point hit area, rather than applying that size outside the button. The scrolling helper excludes the actual Done footer as well as the Finish footer, avoiding drags that land on fixed controls. These are candidate remedies requiring the next native run, not an assertion that the device defect is already verified fixed.
- iPad's second spoken answer exceeded the test's 90-second budget: feedback at 06:42:51, speech started at 06:43:52, speech finished and advanced at 06:44:22, and next-question focus at 06:44:28. The failure screenshot and tree show Question 3 with two answers saved. No deadlock or duplicate advance occurred in this trace. The iPad test now allows 180 seconds for actual speech/focus completion. Product timing and progression are unchanged. A single complete accessibility-tree inventory replaces dozens of repeated remote property queries, retaining all uniqueness and unwanted-control assertions.
- iPhone Statistics contrast was reported on a row inside the native bottom fade, above the tab bar's frame. Contrast findings are now moved into the central viewport and each original label must pass a focused contrast recheck. This does not accept an unobscured contrast failure. Other initial findings each receive their own mandatory recheck.
- iPad's Statistics audit returned Apple's service timeout -56 in landscape and portrait, rather than a located violation. Recovered screenshots show very large text with readable white/gold rows, wrapping labels and no overlap in the fully visible content. This was visually reviewed; it is not a successful automated audit or physical VoiceOver test. The ordinary-size Statistics audit now explicitly specifies the normal text-size launch override, separately from the sustained XXXL and large-text review fixtures. It still must pass the native audit; timeout is not silently converted to success.

The iOS Study product body is byte-for-byte unchanged after removal of explicit Watch-only compilation blocks. Question data, speech coordinator, scoring, persistence, Classic and exams are unchanged. The changed Watch result controls affect the completed Study paths, so those three focused Watch cases rerun; unrelated passed cases remain retained. Windows Swift parsing passed for the three changed Swift files. No portable core or question-bank tests were repeated locally.

Physical VoiceOver, iOS/watchOS 27 and owner acceptance remain unverified. Native simulator evidence must not be represented as those checks. The next release still requires native gates, signed packaging, TestFlight processing/group availability and the verified same-identity private installer.
