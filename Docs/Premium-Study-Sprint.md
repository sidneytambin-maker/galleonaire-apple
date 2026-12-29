# Approved 29 December 2026 sprint — build 73 submitted

Baseline: tested Galleonaire 1.1.0 (68), repository main `2ddcac5`, 1,522 questions. Work branch: `codex/premium-study-expansion`. Preserve original and separate Owner Test apps, app data and tester enrolment. No public App Store release.

## Delivery

Upload the next validated build to the existing App Store Connect app, Owner Testing and Community Beta; submit external Beta App Review. Also update the existing `com.sidneytambin.galleonaire.ownertest` and Watch companion in place using the same validated native executable, established private device-bound signing identity and encrypted installer. Parameterise the existing owner signing script; do not hardcode build 68. Do not reset enrolment or delete either app.

## Working implementation

- Direct full-bank Classic first, Book and Film Quizzes second, Wizarding Exams third; All Questions offers both Classic and Study.
- Study preferences are snapshotted per session. Deferred answers remain out of live statistics until Finish; atomic persistence prevents duplicate scoring. A fresh session finalises and retains a previous saved session's results.
- Explicit bank exhaustion and reshuffle; persisted answer snapshots, source references, missed-answer review, coverage and best streak. Optional new archive fields preserve build 68 sessions.
- iOS feedback uses VoiceOver announcement completion. Watch feedback uses AVSpeechSynthesizer with `prefersAssistiveTechnologySettings` and completion delegate. Lifecycle cancellation invalidates pending advancement. No timer estimates VoiceOver speech completion. Physical-device speech/interruption verification is not yet available and must not be claimed.
- Approved website gold coin artwork reused; vector simplified coin rendered as opaque 1,024-pixel native icons. The full coin is shown through a decorative coin-only viewport with real SwiftUI heading/strapline text outside it.

## Desktop evidence

Windows desktop `SIDNEYTAMBIN`, Swift 6.4.3: five targeted core tests passed, zero failures, 29 December. Tests cover both preferences in every scope; no repeated questions before exhaustion; explicit reshuffle; stale/double answer rejection; restored state; deferred privacy; single finish; legacy session and statistics continuity. Log: sibling `galleonaire-study-evidence/premium-study-core.log`. An earlier run used the old automatic-reshuffle expectation, which has been updated to the approved explicit choice. Subsequent integrated and native evidence is recorded below.

## Delivery status

Version 1.2.0 build 73 passed its required checks, signed and uploaded successfully at 15:36:58 UTC on 29 December 2026. Apple processing is VALID and both existing testing groups contain this build. Owner Testing is internally active; the existing owner's account remains INVITED with its separately reported account-binding problem unresolved. Community Beta is WAITING_FOR_BETA_REVIEW. No tester enrolment was reset and no public App Store release was submitted. The matching private Owner Test package is signed and encrypted for the registered owner phone and Watch; its private HTTPS page, exact version, manifest and IPA response were verified at 16:04:49 UTC after a temporary DNS publication delay. The installer expires at 17:42 UTC; its secret address is kept out of the repository. See Release-73-Verification.json for exact evidence and unresolved delivery gates.

## Platform references

- https://developer.apple.com/documentation/uikit/uiaccessibility/announcementdidfinishnotification
- https://developer.apple.com/documentation/avfaudio/avspeechutterance/prefersassistivetechnologysettings
- https://developer.apple.com/videos/play/wwdc2020/10022/

Approved assets are in the existing OneDrive Desktop/Galleonaire Branding folder. The full coin's Latin rim remains unchanged. `Reference/Branding/approved-coin.svg` is the approved simplified design; `icon-export.html` renders it without altering its geometry. No new music was created or regenerated.

## Integrated library reconciliation

The 1,522 validated baseline records are byte-for-field unchanged after JSON decoding. 448 newly drafted questions were individually reviewed; two were excluded because a different source/version did not make the underlying fact distinct (Luna's earrings and the Gringotts dragon breed). Earlier working drafts for the Burrow's village and Bill's steaks were also discarded before this candidate set. The 446 approved additions bring the library to 1,968. Do not describe the similarity algorithm as proof of factual accuracy or uniqueness.

| Bank | Before | Added | Final |
| --- | ---: | ---: | ---: |
| Philosopher's Stone | 205 | 0 | 205 |
| Chamber of Secrets | 131 | 69 | 200 |
| Prisoner of Azkaban | 135 | 49 | 184 |
| Goblet of Fire | 152 | 48 | 200 |
| Order of the Phoenix | 135 | 64 | 199 |
| Half-Blood Prince | 106 | 94 | 200 |
| Deathly Hallows | 144 | 56 | 200 |
| Whole Series | 381 | 0 | 381 |
| Movies | 133 | 66 | 199 |
| Total | 1,522 | 446 | 1,968 |

The goal was approximately 200 per thinner bank, not padding to a quota. Prisoner remains 184; Order and Movies remain 199 after rejecting overlaps. Every bank supports fifteen distinct prize levels plus Swap. All additions appear in Classic and Study; 444 are eligible for exams, with two elementary questions excluded from the intermediate/expert papers.

Sources include the novels' chapter references, the Harry Potter Lexicon's attributed chapter notes, official Harry Potter features, Bloomsbury, Warner Bros. Studio Tour, British Council film credits, Art Directors Guild, original film-credit programmes, film cast/crew records and official filming-location owners. No chapter numbers, scene timestamps or page counts were invented. Only the selected novel's content is shown in book questions; wider spoilers on external reference pages are not included in feedback. Original wording and concise factual explanations are used. Research-derived output is capped at 200 words per independent web source (observed maximum 181).

Reviewed record hashes and individual fact decisions are in Reference/premium-editorial-review.json; draft exclusions are retained. Reference/premium-similarity-candidates.json contains 1,411 prioritised comparison pairs, including low-score nearest neighbours, not 1,411 duplicate claims. Manual wording changes removed incidental answer clues (for example the maze riddle's questioner, the creature in Patronus practice and the identity attached to an obituary). Shared characters or scenes with different facts are not automatically duplicates. The edition distinction for Hermione's film gown is explicit.

Scripts/validate_premium.py verifies baseline preservation, complete review decisions, exact exclusive-bank totals, stable IDs, fact keys, exact prompt uniqueness, source-word budgets, every Classic ladder and all twenty exam papers. Reference/premium-reconciliation.json lists all new IDs and final intermediate/expert counts. Approved questions are compiled into library-bank.json and the separate exam-additions.json supplement; old exam classifications and Classic prize levels remain intact.

Windows desktop package checks: 103 existing Python tests executed; six failures were caused by the old synthetic IPA fixture omitting the newly required library/supplement. The fixture was updated and all 16 affected package tests passed, including missing/stale resources on either platform. Other previously passing checks were retained. The final release's Linux job passed all 106 Python checks.

Windows Swift 6.4.3 integrated run: 76 tests in 402.936 seconds; 75 passed and one retained count assertion still expected 522 additions rather than 968. Corrected that assertion. The affected count check plus the Study feedback/save/result check then passed (2 tests, zero failures, 5.194 seconds). This also verifies the final immediate explanation text and that completed results omit their private deferred statistics shadow. No full-suite repeat was needed. Logs are in the sibling galleonaire-study-evidence folder.

## Final native and release evidence

The integrated Linux Swift suite passed all 76 tests in release run 52522012573; unchanged core evidence was retained for build 73. Deterministic bank validation passed for all 1,968 unique records, nine Classic ladders and twenty full exam papers. The final release passed 106 Python tests. Build 73 uses source commit b160ad929b60162fc9f5e3f784eb2679717bf382, Apple product tree cd69d0c9cad20c2d253fd3e00bcfedf6717d54a6.

Native validation used Xcode 27.2, iPhone 18 Pro Max and iPad mini (A20 Pro) on iOS 27.2, and Apple Watch Ultra 4 (49mm) on watchOS 27.2. Twelve focused scenarios passed: five phone, two tablet and five Watch. Coverage includes direct Classic/menu entry, O.W.L. submission/review, N.E.W.T. next/save/resume, Statistics, immediate Study resume/finish, deferred neutral answers/save/resume/exhaustion/reshuffle/results, and home accessibility. iPad checks included landscape and automated accessibility audits. Desktop core fixtures exercise both feedback preferences across every bank rather than multiplying identical native scenarios.

Exact unchanged phone evidence from run 52541984219 was reused. Three unchanged non-Study Watch scenarios from run 52523622359 were retained with reviewed-file proof; build 73 reran and passed both affected Watch Study scenarios (275.092 and 199.812 seconds). A Watch-only unavailable DisclosureGroup was replaced with a labelled native expansion button. Result screens now scroll to the result heading. A locale-formatted count assertion and an overly short simulator accessibility timeout were corrected without changing product behaviour. Passed tests were retained rather than starting the sprint again.

Screenshots and accessibility trees were inspected for category cards, neutral Study progress, coloured/icon/text feedback, result headings, Statistics and the native Watch coin icon. Automated checks cover accessible labels, selected screen contrast/clipping, navigation and larger-text states. Physical-device VoiceOver, slower speech/interruption behaviour and every hardware model were not available; simulator checks do not prove those behaviours. A minor singular/plural result sentence remains ("1 unique questions attempted"); no claim of flawless copy is made.

The signing runner performed the remaining Watch validation and archive in one Mac allocation. The signed phone and embedded Watch packages were inspected, uploaded, and independently read back: both contain the exact reviewed 1,968-question library. Apple retained the precise beta notes, group assignments, review notes and automatic notifications. External review remains an Apple-controlled gate; the read-only monitor checks at a thirty-minute cadence and disables itself after verified availability. The private Owner Test copy retains the identical native executable sections and existing owner-test identities; CMS signatures and exact device-bound profiles passed verification. Neither installed app needs to be deleted.
