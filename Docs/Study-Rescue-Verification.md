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
| Release/persistence safeguards | 106 Python tests passed on Windows after integration |
| Sustained native experience | Added real speech-driver test through Settings and category entry: 20 consecutive iPhone Immediate answers, deferred run, Movies/Whole Series, exit during feedback, relaunch/resume, background, exact totals and review. Pending native execution |
| Native focus/control order and visual layout | Per-transition logs, full button inventories and screenshots configured. Static Study foreground/background contrast ranges from 8.59:1 to 15.69:1; native rendering and swipe order remain pending. The sustained Movies run requests the largest accessibility text size on iPhone/iPad |
| Actual physical VoiceOver | Not available in this environment. Sidney's build 73 test remains failed; corrected candidate is not fully accepted until physical-device confirmation |
| Classic/exams/statistics | Existing regression suite retained; native integration pending |
| Signed candidate / distribution | Pending native gates, signing, upload and private owner package. Version 1.2.1 requested; no build availability claimed |

No public App Store release is authorised. The candidate must update the existing Owner Test bundle in place and use the established TestFlight groups, without deleting installed apps or resetting tester accounts.
