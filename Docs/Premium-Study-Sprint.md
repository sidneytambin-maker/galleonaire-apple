# Approved 29 December 2026 sprint — in progress

Baseline: tested Galleonaire 1.1.0 (68), repository main `2ddcac5`, 1,522 questions. Work branch: `codex/premium-study-expansion`. Preserve original and separate Owner Test apps, app data and tester enrolment. No public App Store release.

## Delivery

Upload the next validated build to the existing App Store Connect app, Owner Testing and Community Beta; submit external Beta App Review. Also update the existing `com.sidneytambin.galleonaire.ownertest` and Watch companion in place using the same validated native executable, established private device-bound signing identity and encrypted installer. Parameterise the existing owner signing script; do not hardcode build 68. Do not reset enrolment or delete either app.

## Working implementation

- Direct full-bank Classic first, Book and Film Quizzes second, Wizarding Exams third; All Questions offers both Classic and Study.
- Study preferences are snapshotted per session. Deferred answers remain out of live statistics until Finish; atomic persistence prevents duplicate scoring. A fresh session finalises and retains a previous saved session's results.
- Explicit bank exhaustion and reshuffle; persisted answer snapshots, source references, missed-answer review, coverage and best streak. Optional new archive fields preserve build 68 sessions.
- iOS feedback uses VoiceOver announcement completion. Watch feedback uses AVSpeechSynthesizer with `prefersAssistiveTechnologySettings` and completion delegate. Lifecycle cancellation invalidates pending advancement. No timer estimates VoiceOver speech completion. Physical-device speech/interruption verification is not yet available and must not be claimed.
- Approved website gold coin artwork reused; vector simplified coin rendered as opaque 1,024-pixel native icons. The full coin is shown through a decorative coin-only viewport with real SwiftUI heading/strapline text outside it.

## Passing evidence so far

Windows desktop `SIDNEYTAMBIN`, Swift 6.4.3: five targeted core tests passed, zero failures, 29 December. Tests cover both preferences in every scope; no repeated questions before exhaustion; explicit reshuffle; stale/double answer rejection; restored state; deferred privacy; single finish; legacy session and statistics continuity. Log: sibling `galleonaire-study-evidence/premium-study-core.log`. An earlier run used the old automatic-reshuffle expectation, which has been updated to the approved explicit choice. No native UI checks have run for this sprint yet.

## Still required

Research and audit genuine additions toward 200 per thinner book and Movies, without padding; baseline reconciliation and semantic duplicate review; dynamic count/rules text; current native UI tests and targeted speech-completion tests; native compilation and screenshots; updated release/package verification and metadata; TestFlight and private owner delivery. Do not report the sprint complete from the desktop checks alone.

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

Windows desktop package checks: 103 existing Python tests executed; six failures were caused by the old synthetic IPA fixture omitting the newly required library/supplement. The fixture was updated and all 16 affected package tests passed, including missing/stale resources on either platform. Other previously passing checks were retained. Native device/simulator results remain pending; this record is not a release completion claim.

Windows Swift 6.4.3 integrated run: 76 tests in 402.936 seconds; 75 passed and one retained count assertion still expected 522 additions rather than 968. Corrected that assertion. The affected count check plus the Study feedback/save/result check then passed (2 tests, zero failures, 5.194 seconds). This also verifies the final immediate explanation text and that completed results omit their private deferred statistics shadow. No full-suite repeat was needed. Logs are in the sibling galleonaire-study-evidence folder.
