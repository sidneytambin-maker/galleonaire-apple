# Native 79: evidence and focused continuation

Source `12e89d710cddf9b276cb176df5353f62c764c69d`, run `52640436527`, native job `162900711157`.

The free standard Intel runner allocated successfully. Xcode 26.6 compiled the iPhone/iPad and Watch test targets. Actual simulator runtimes were iOS 26.5 and watchOS 26.5. These results do not establish iOS/watchOS 27 or physical VoiceOver behaviour.

The job reached its 120-minute limit before signing. No build 79 IPA was uploaded or made installable.

## Observed failures

- iPhone XCTest was killed before establishing its connection; no iPhone test case ran.
- iPad's sustained Study test completed six immediate spoken answers and eight deferred answers, including alternating accuracy, save/resume, results and the corrected review filter. It then failed opening Settings after relaunch at XXXL text. The screenshot and accessibility tree show Game still selected, with the native tab strip's Next Page button covering the clipped Settings tab. The old test trusted hittability without verifying selection.
- Watch's sustained test selected the feedback preference successfully, relaunched, then queried its selected state without scrolling the lazy Settings list back to the preference. Its first assertion after relaunch failed before Study began.
- Watch's transient visual-feedback assertion ran into an accessibility snapshot timeout. Those checks now use the real speech driver, matching the existing sustained spoken test, rather than racing a short non-spoken display interval.
- Apple's combined iPad accessibility audits returned timeout -56, not a reported contrast or label violation. The next pass runs the same audit types separately; it does not suppress these failures.
- Watch O.W.L. entry, neutral answers, submission and review completed successfully in 688 seconds. Only that completed case is retained, with immutable source, exact test-harness blob changes, matching native toolchain and completed-case log verification. Incomplete cases are not retained.

## Changes for the continuation

Native tab selection now follows the observed page controls and verifies the selected tab. Preference persistence is checked after revealing the saved choice, without selecting it again. Product code and the 2,000-question bank are unchanged.

XcodeGen 2.49.1 now uses its official universal release binary and GitHub-published SHA-256, preserving its bundled presets. This removes the observed eleven-minute Intel Homebrew source build. Hosted simulator inventory is recorded and inherited devices stopped before the single-device pass. A killed XCTest bootstrap can recover once only if no test or suite started; both attempts' artifacts are preserved. Functional failures never trigger that retry.

The native job has a bounded 210-minute budget to accommodate measured Intel simulator times and signing, replacing the insufficient 120-minute limit. Signing still requires all outstanding native gates to pass. One release is active at a time; no paid runner is used.

Local checks: six runtime/bootstrap guard tests passed; both changed Swift UI-test files parsed with the existing Windows Swift 6.4.3 toolchain. The pinned XcodeGen archive digest, executable and presets layout were verified. These are harness checks, not native execution or physical VoiceOver acceptance. Existing portable product/core/question evidence remains retained.
