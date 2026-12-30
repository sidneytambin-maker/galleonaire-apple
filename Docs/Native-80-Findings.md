# Native 80: verified progress and remaining repairs

Source `61a5d28743429b102ac439a80868cd829a4decbc`, run `52659745572`, native job `162964938142`; Xcode 26.6, iOS/watchOS 26.5 simulators on the standard free Intel runner.

## Passed evidence retained

- iPhone sustained Study: 20 alternating immediate answers, eight deferred All Questions answers, two Movies and two Whole Series answers. Settings persistence, save/resume, background/foreground, repeated activation, automatic advancement, exact results and missed-answer filtering passed through the real entry points.
- iPhone O.W.L., N.E.W.T., deferred/exhaustion, Classic/exam/statistics smoke cases passed.
- iPad home accessibility audit passed.
- Watch N.E.W.T. and Classic/exam/statistics smoke passed. Watch O.W.L. remains the completed pass from native 79.
- Captured iPhone transitions contained 36 speech starts, 33 completed speech callbacks and 35 advances across the scenarios, with no duplicate advance for any session/cycle/question. Interrupted/finished sessions account for different event totals; counts alone do not prove VoiceOver. Physical VoiceOver remains unverified.

## Remaining failures and focused fixes

- Watch's toolbar put Save and Close and Finish in overlapping frames. Native toolbar wrappers also exposed three matching Finish descendants to XCTest. Study now uses a Watch-only, fixed bottom action area with two separate wrapping text buttons; neither action requires scrolling the paper. The iOS Study body is unchanged after removing the explicit Watch conditional branches, verified against immutable source.
- At XXXL size, iPad's Game tab was entirely absent on the second page of the native tab strip. The test now activates the observed Previous Page control before locating Game; it no longer scrolls Settings content looking for an absent tab.
- Landscape Statistics reported a contrast issue for a row near the native bottom tab bar. The audit now identifies tab-bar occlusion, scrolls the original element fully clear and repeats its contrast check. Actual unobscured contrast failures still fail the gate. If Apple's audit service itself returns timeout -56 in landscape, a screenshot is retained for visual review and the same audit types must pass in portrait. This is not physical screen-reader verification.
- Native diagnostic export streamed broad system speech logs for approximately 32 minutes. It now saves only the app's transition log directly to an artifact, with a 120-second export bound and no per-line console streaming.
- The main evidence upload failed at GitHub's artifact-service creation request; the smaller fallback log artifact survived. The next pass retains review screenshots, accessibility text, summaries and transition logs without thousands of raw xcresult files or long screen recordings. Native 80 screenshots were not recovered and have not been claimed visually reviewed.

All outstanding checks run again; completed unaffected cases are retained using exact commit/blob comparisons, the same toolchain, explicit completed-case logs and platform-specific scope checks. A changed Watch Study screen cannot reuse a Watch Study pass. The bank, scoring, persistence, speech coordinator, Classic and exam logic are unchanged. Local reuse-safety tests: 21 passed; changed Swift files parsed using Windows Swift. These do not substitute for the pending native run.

Native 80 reached its 210-minute job limit. No signing or upload took place. Neither TestFlight nor a private owner installer is available for this candidate yet. No public release is authorised.
