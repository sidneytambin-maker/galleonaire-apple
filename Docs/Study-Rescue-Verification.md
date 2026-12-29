# Study rescue: build 73 failed owner acceptance

## Findings and accountability

Sidney's physical iPhone test of 1.2.0 (73) failed the agreed experience: answers did not always advance automatically, continuation controls appeared, and VoiceOver focus moved unpredictably. The same shared implementation affected individual books and All Questions. Build 73 is not an accepted accessibility baseline. Its Community Beta relationship has been removed; installed apps, owner enrolment and saved data are preserved.

Confirmed implementation defects in build 73:

* An unsuccessful accessibility announcement completion paused indefinitely and required replay. Audio interruption notifications also paused feedback without distinguishing interruption beginning from ending. These contradicted automatic advancement without extra controls.
* A task keyed by answer, scene and replay state cancelled feedback and reset focus. Answer buttons disappeared when selected, removing the focused accessibility element. The view then scrolled to feedback. These provided multiple competing focus and progression paths.
* Announcement identity was based on text. Repeated deferred confirmations could not uniquely identify an answer occurrence. VoiceOver changes were not observed by the progression driver.
* The previous short simulator runs exercised the non-VoiceOver reading timer. Accessibility-tree checks did not prove actual spoken VoiceOver behaviour, cancellation or sustained play. The earlier validation was insufficient; it must not be described as physical VoiceOver verification.

## Corrective implementation

One portable transition machine owns the current session, cycle, question and playback generation. Answer submission and advancement both compare the full question occurrence. Repeated publications, duplicate completion, stale cancellation and old-session callbacks cannot advance a later question. Backgrounding and exit invalidate playback; resume restores the persisted answer before continuing. Unexpected speech cancellation restarts the current feedback automatically, without a replay button.

One native speech adapter uses AVSpeechUtterance object identity and completion on iPhone/iPad and Watch. Assistive-technology speech preferences are requested. Question speech remains native VoiceOver focus. Non-VoiceOver presentation uses a cancellable reading allowance; it is not used to guess VoiceOver speech duration. This design still requires actual device confirmation of coexistence with VoiceOver and interruptions.

The redesigned shared screen retains four answer controls through feedback, with a gold/green question card, stable labels, neutral progress and visible text/icon correctness. One focus request is issued per question transition. Save and Close stops callbacks and preserves progress; Finish commits once and opens the summary and complete answer review. Deferred play shows no correctness or live correctness statistics. Settings uses two labelled native choices and retains the saved session's original preference. Reduced Motion uses static feedback. Rules and briefing use the same Save and Close wording; obsolete pause/replay instructions have been removed.

## Study control inventory

| State | Meaningful controls |
| --- | --- |
| Ordinary question | Four answer buttons, Save and Close, Finish |
| Immediate or deferred feedback | Same four locked answer actions, Save and Close, Finish; feedback is informative text |
| Exhausted bank | Reshuffle and continue, Save and Close, Finish |
| Results | Review answers, optional Incorrect answers only filter, Done |
| Settings | Immediate feedback, Results at the end |

There is no ordinary Next, Continue, Pause, Replay or hidden accessibility-only advancement control. The native regression test records every exposed button and the accessibility tree before and during feedback for each tested scope. These inventories must be inspected alongside rendered screenshots, not treated as proof of physical swipe order.

## Question reconciliation

| Bank | Build 73 | Added | Candidate |
| --- | ---: | ---: | ---: |
| Philosopher's Stone | 205 | 0 | 205 |
| Chamber of Secrets | 200 | 1 | 201 |
| Prisoner of Azkaban | 184 | 16 | 200 |
| Goblet of Fire | 200 | 3 | 203 |
| Order of the Phoenix | 199 | 5 | 204 |
| Half-Blood Prince | 200 | 3 | 203 |
| Deathly Hallows | 200 | 3 | 203 |
| Whole Series | 381 | 0 | 381 |
| Movies | 199 | 1 | 200 |
| Total | 1,968 | 32 | 2,000 |

Each new prompt, four options, correct answer, explanation, difficulty and source was individually reviewed. Sources include official Harry Potter features, the chapter-indexed Harry Potter Lexicon, and Rick Steves' filming-location guide corroborated by London Walks and South Western Railway. The movie question tests a filming location, not a book-only event. No invented film timestamp or page number is used. References that contain later-book commentary are not copied into book-specific feedback.

The comparison queue contained 97 related pairs for the retained additions. Different gifts, characters and events were checked for distinct tested facts; score thresholds alone did not approve questions. One proposed Lockhart quiz-length question was rejected as a rewording of ga_09_54 and replaced with a separately verified Deathly Hallows detail. The rejection remains in the editorial ledger. No existing record was removed or rewritten. The baseline canonical hash proves all 1,968 records remain identical; `Reference/study-rescue-question-baseline.json` identifies the 32 new fact keys and `premium-reconciliation.json` records their IDs and all 20 exam pool counts.

All additions enter the single gameplay library and their eligible exam pools. The nine category counts sum to All Questions. Every category retains two or more questions at each of the 15 Classic levels, supporting the ladder plus Swap. All ten subjects still support complete O.W.L. and N.E.W.T. papers.

## Verification ledger before native candidate

| Requirement | Evidence / current limit |
| --- | --- |
| Exact-once automatic progression | Four Windows Swift transition tests passed: 480 alternating answers across all ten scopes and both modes, cancellation, stale/duplicate callbacks, restore, background, VoiceOver mode changes, exhaustion and explicit reshuffle |
| Question count and preservation | Deterministic validation passed: exactly 2,000; 32 additions; all 1,968 existing records unchanged; all nine ladders and 20 exams constructible |
| Release/persistence safeguards | 111 Python tests passed in release 76 (2.935 seconds); unchanged core evidence was retained from successful release 75. All 80 Swift core tests are accounted for: 79 unchanged passing checks retained from release 74, plus the corrected exact-count assertion rerun successfully in release 75. The reuse proof verifies the only core-suite difference is the expected additions count changing from 968 to 1,000; product code and resources are identical |
| Sustained native experience | Added real speech-driver test through Settings and category entry: 20 consecutive iPhone Immediate answers, deferred run, Movies/Whole Series, exit during feedback, relaunch/resume, background, exact totals and review. Release 75 completed the 20-answer sequence and exact summary, then failed at review; the corrected review and remaining paths are blocked before release 76 native execution |
| Native focus/control order and visual layout | Per-transition logs, full button inventories and screenshots configured. Static Study foreground/background contrast ranges from 8.59:1 to 15.69:1; native rendering and swipe order remain pending. The sustained Movies run requests the largest accessibility text size on iPhone/iPad |
| Actual physical VoiceOver | Not available in this environment. Sidney's build 73 test remains failed; corrected candidate is not fully accepted until physical-device confirmation |
| Classic/exams/statistics | Existing regression suite retained; native integration pending |
| Signed candidate / distribution | Pending native gates, signing, upload and private owner package. Version 1.2.1 requested; no build availability claimed |

No public App Store release is authorised. The candidate must update the existing Owner Test bundle in place and use the established TestFlight groups, without deleting installed apps or resetting tester accounts.

## Native runner route

Release 75's first native allocation ended before any steps ran: GitHub reported "The job was not acquired by Runner of type hosted even after multiple attempts". The existing bounded retry retained the successful unit job. No duplicate native run was started. GitHub's [Xcode 27 image documentation](https://blog.github.com/changelog/2026-10-15-xcode-27-runner-image-generally-available/) confirms this image is Apple Silicon only; switching to an Intel label would not provide the required toolchain. The authorised Xcode Cloud inventory from 28 December (run 52364803667) returned zero configured products for this app. No remote Apple development tool is exposed in this session. Windows portable verification is complete; native SwiftUI, simulator interaction and the original distribution archive still require the existing Mac route. No paid service or unofficial SDK was introduced.

## Native release 75 findings and targeted follow-up

Xcode 27.2 compiled the iPhone and embedded Watch targets. On iPhone 18 Pro Max / iOS 27.2, the O.W.L. and N.E.W.T. navigation scenarios passed, as did deferred save/resume and explicit exhaustion. The sustained real AVSpeech driver run completed 20 alternating answers, save/resume and background/foreground, and produced exactly 10 correct, 10 incorrect and 20 unique questions. It then failed at the results filter. This is simulated native speech, not physical VoiceOver.

The captured result screenshot showed the filter visually present. The accessibility tree proved the DisclosureGroup identifier propagated to the switch and every answer row, replacing their own identifiers. The repair uses one explicit expansion button, separate filter/review content, a fixed Done toolbar action, and omits duplicated per-category text when there is only one selected category. The ordinary screen's complete button inventory contained four answer buttons plus Save and Close and Finish as hittable controls; underlying menu/tab controls were non-hittable. Physical VoiceOver modal isolation is not established by that inventory.

Two infrastructure failures also require affected checks to run again: the short Study test runner terminated while awaiting an accessibility snapshot, and the iPad runner crashed before executing tests. A large-text exam snapshot query timed out. No failed scenario is counted as passed. The follow-up uses fresh standalone simulators, narrows the known answer lookup to buttons, retains only the two completed unchanged exam scenarios and the unchanged core suite, and reruns Study, large-text/statistics and unexecuted iPad/Watch checks. The original device had shut down before log export; the collector now restores it only for stored-log extraction, and Study event logging uses persisted notice level. No upload or installer was produced from failed release 75.

The free macOS 26 ARM image was also checked against its published installed-software inventory: it contains Xcode 26.x, not the required Xcode 27/iOS 27 runtime. It is not an equivalent replacement for this native gate. GitHub reported no broad Actions incident at the time of the capacity check; that does not override the exact runner-acquisition failures recorded on this run.

## Actual release status: 29 December 2026, 20:17 UTC

Candidate source is `f0ee67badc37f141dda9eff1aa7195f56df622b0`, requested version 1.2.1 / build 76. [Release run 52583168793](https://github.com/sidneytambin-maker/galleonaire-apple/actions/runs/52583168793) completed unsuccessfully after eight hosted-Mac allocation attempts. Every attempt had an empty runner identity, zero steps, and GitHub's exact annotation: "The job was not acquired by Runner of type hosted even after multiple attempts". `Study-Rescue-Runner-Evidence.json` records all eight job IDs. Successful unit evidence was retained throughout; no duplicate Mac job was launched.

No current native test, archive, signing or upload step ran. There is no build 76 TestFlight availability, Beta App Review submission or new private owner installer. The unused private-tunnel warmup was closed without publishing a package. Build 73 remains the installed, failed owner-acceptance baseline and is not being promoted. Existing apps, saved records, tester enrolment and signing identities were preserved.

The outstanding gates are the corrected native Study/results interactions, iPad and Watch execution, native timeline and screenshot review, signed archive verification, App Store Connect processing/group distribution/external beta review, and private owner packaging. Physical VoiceOver remains unavailable here and requires owner acceptance of a delivered candidate; simulator results cannot establish that acceptance. No routine action is being transferred to Sidney. This sprint remains incomplete because the available Mac infrastructure did not allocate a runner.

## Native attempt 9 and targeted speech-lifecycle follow-up

The single resumed attempt acquired its Mac on 29 December at 20:37 UTC. It compiled successfully and passed ordinary Study save/resume on iPhone and iPad, deferred feedback and exhaustion on iPhone, and the iPad home accessibility audit. The iPad speech timeline recorded six completed utterances with exactly one advance each, including save/resume and background recovery; no duplicate advance was recorded. This is simulator AVSpeech evidence, not physical VoiceOver.

Three failures remain actionable. The large-text exam test spent about twenty minutes timing out in an accessibility query when tapping the visible native confirmation button. The following iPhone speech test logged feedback requested but no speech-start or completion callback. The iPad sustained test reached the correct six-answer result but tapped the labelled outer Toggle row rather than its nested native switch; the captured hierarchy and image show the filter still off. Watch did not run because the shell stopped after phone-stage failure. No signing or upload ran.

The follow-up gives each feedback utterance its own retained AVSpeechSynthesizer, avoids stopping an idle driver, and releases a completed driver without calling stopSpeaking on it. The absent speech callback is confirmed; the underlying system-service cause is not yet established. This lifecycle repair must pass native execution before it is described as resolved. Speech tests run first, before the known large-text snapshot stall; audio-service logs are included for diagnosis. The results test targets the actual nested switch. The exam confirmation tap resolves the button within its alert, then uses its observed centre. All existing assertions remain. Both phone and Watch stages execute in one Mac allocation, accumulating failures so signing remains blocked if either fails. Each new release is limited to one runner-allocation attempt.

Nineteen targeted reuse-safeguard tests passed locally. The unchanged question bank and core suite were not rerun. Exact reviewed blob transitions retain only completed non-Study exam checks; every affected Study check runs again. The next candidate is still private/beta only, and no installer availability is claimed.

## Supported Xcode 26 release route

Apple's [current upload minimum](https://developer.apple.com/support/upcoming-requirements/requirement-20260428a/) is Xcode 26 with iOS/watchOS 26 SDKs. The [Xcode 27 minimum begins in April 2027](https://developer.apple.com/app-store/submitting/). Our earlier Xcode-27-only script was a project constraint, not Apple's December 2026 upload requirement. Dismissing Xcode 26 solely because it could not run the 27.2 simulator was too restrictive for beta delivery.

The public repository can use the free standard macos-26 ARM runner. Its published image contains stable Xcode 26.6, iOS/watchOS 26.5 SDKs and 26.x simulators. The app still deploys to iOS 17 and watchOS 10, uses Swift 5 language mode and a Swift-tools 5.10 package. No deployment target, question, saved-data format or app API was changed for this route. The speech preference API dates to iOS 14/watchOS 7. Native compilation remains the definitive compatibility gate.

The release selects stable Xcode 26, validates both SDK minimums, selects the newest actually installed compatible simulator version, and records actual toolchain/runtime evidence. It does not hard-code 27.2 or label 26.x evidence as 27. All focused native platform tests run on this route rather than recycling 27.x UI results for a different SDK build. Completed portable unit/core evidence is retained. One bounded native allocation, existing signing, embedded Watch verification, TestFlight delivery and the private Owner Test identity remain required. Physical VoiceOver and current-candidate iOS/watchOS 27 behaviour remain unverified unless directly tested.

Xcode Cloud legitimately includes 25 compute hours monthly with Developer membership. Zero existing products means it is unconfigured, not impossible. Apple's documented initial setup uses interactive Xcode and SCM-provider authorization; subsequent workflows can be managed through App Store Connect. The current headless runner/API connection does not supply that initial signed-in Xcode setup. No new repository/account permissions, terms or subscription were accepted. The existing GitHub signing route on macos-26 avoids introducing that onboarding dependency.

## Intel capacity alternative

Release 78's macos-26 job ended without a runner or steps. GitHub additionally identified macOS ARM capacity constraints. The free standard `macos-26-intel` pool is a distinct supported alternative; its published image contains stable Xcode 26.6, iOS/watchOS 26.5 SDKs and installed 26.x simulators. No app code or architecture override is needed: Xcode builds device architectures for the signed archive independently of the simulator host architecture. The next release changes only the runner label and release request, retains the completed portable evidence, and allows one native allocation. Native compilation, all focused platform checks and signing gates remain mandatory. No installation availability is claimed.
