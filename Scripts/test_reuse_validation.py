from datetime import datetime, timezone
import unittest
import json
from pathlib import Path
import tempfile
from unittest.mock import patch
import reuse_validation
from reuse_validation import eligible, reviewed_test_changes, parse_model_report, baseline_run, passed_focused_tests


class ReuseValidationTests(unittest.TestCase):
    def test_speech_recovery_retains_only_unchanged_watch_code(self):
        source = "common\n#if os(iOS)\n#if DEBUG\nfault\n#endif\nrecovery\n#else\nwatch\n#endif\n"
        self.assertEqual(reuse_validation.without_ios_blocks(source), "common\nwatch\n")
        self.assertNotEqual(reuse_validation.without_ios_blocks(source.replace("watch", "other")), "common\nwatch\n")
        with self.assertRaises(ValueError):
            reuse_validation.without_ios_blocks(source[:-8])
        proof = {"iosSpeechUI": {"base": "previous"}}
        self.assertFalse(reuse_validation.reviewed_native_changes({}, proof, "iPhone", ["testAStudySpeechSettingsAndRecovery"]))

    def test_watch_only_body_cannot_retain_changed_ios_or_study_watch_evidence(self):
        path = "Apple/App/StudyPlayView.swift"
        before = "struct Study {\n            .toolbar { unchanged }\n}\n"
        after = "struct Study {\n            #if os(watchOS)\n            .safeAreaInset { controls }\n            #else\n            .toolbar { unchanged }\n            #endif\n}\n"
        proof = {"commit": "baseline", "corrections": [], "watchStudyUI": {"baselineBlob": "old", "currentBlob": "new"}}
        changes = {path: ("old", "new")}
        with patch.object(reuse_validation, "git", side_effect=[before, after]):
            self.assertTrue(reuse_validation.reviewed_native_changes(changes, proof, "iPhone", ["testAStudySpeechSettingsAndRecovery"]))
        with patch.object(reuse_validation, "git", side_effect=[before, after]):
            self.assertFalse(reuse_validation.reviewed_native_changes(changes, proof, "Watch", ["testAStudySpeechSettingsAndRecovery"]))
        with patch.object(reuse_validation, "git", side_effect=[before, after.replace("toolbar { unchanged", "toolbar { changed")]):
            self.assertFalse(reuse_validation.reviewed_native_changes(changes, proof, "iPhone", ["testAStudySpeechSettingsAndRecovery"]))
        with patch.object(reuse_validation, "git", side_effect=[before, after]):
            self.assertTrue(reuse_validation.reviewed_native_changes(changes, proof, "Watch", ["testNEWTNextNavigationAndSavedAnswer"]))

    def test_completed_case_in_cancelled_job_requires_exact_product_and_toolchain(self):
        path = "Apple/WatchUITests/GalleonaireWatchUITests.swift"
        configuration = {"runner": "macos-26-intel", "xcodeMajor": 26}
        proof = {"run": 79, "commit": "baseline", "job": 123, "tests": {"Watch": ["exam"]},
                 "corrections": [{"path": path, "baselineBlob": "old", "currentBlob": "new"}]}
        request = {"nativeHarnessFollowup": proof, "nativeToolchain": configuration}
        run = {"head_sha": "baseline", "status": "completed", "head_branch": "main",
               "path": ".github/workflows/testflight.yml", "created_at": datetime.now(timezone.utc).isoformat()}
        jobs = {"jobs": [{"id": 123, "status": "completed", "conclusion": "cancelled"}]}
        def check(log, changed=False, sdk=26):
            def git(*args):
                if args[0] == "show": return json.dumps({"nativeToolchain": {**configuration, "xcodeMajor": sdk}})
                if args[0] == "diff": return "Apple/App/GameView.swift" if changed else path
                return "old" if args[1].startswith("baseline:") else "new"
            with tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary); (root / "Docs").mkdir()
                (root / "Docs/Release-Request.json").write_text(json.dumps(request))
                with patch.object(reuse_validation, "ROOT", root), patch.object(reuse_validation, "api", side_effect=[run, jobs]), \
                     patch.object(reuse_validation, "git", side_effect=git), patch.object(reuse_validation, "completed_job_log", return_value=log):
                    return reuse_validation.retained_native_harness_checks("watch", "Tests", ["exam"], "Watch")
        passed = "Starting watch-ui-tests\nTest Case '-[Tests.Tests exam]' passed\nTest Case '-[Tests.Tests study]' started\nCancelled"
        self.assertEqual(check(passed), ["exam"])
        for log in [passed.replace("exam]' passed", "exam]' started"), passed + "\nTest Case '-[Tests.Tests exam]' failed", passed + "\nStarting watch-ui-tests"]:
            with self.assertRaises(ValueError): check(log)
        with self.assertRaises(ValueError): check(passed, changed=True)
        with self.assertRaises(ValueError): check(passed, sdk=27)

    def study_followup(self, wrong_blob=False, unrelated=False, cancelled=False, release=False, coordinator=False, driver_change=False, reviewed_lifecycle=False):
        names = ["Apple/App/StudyPlayView.swift", "Apple/UITests/GalleonaireUITests.swift", "Apple/WatchUITests/GalleonaireWatchUITests.swift"]
        if coordinator: names.append("Apple/App/StudyFeedbackCoordinator.swift")
        request = {"studyFollowupRun": 70, "verifiedStudyCorrections": [
            {"path": name, "baselineBlob": "old", "currentBlob": "new"} for name in names]}
        request["reviewedStudySpeechLifecycleRecovery"] = reviewed_lifecycle
        run = {"path": ".github/workflows/testflight.yml", "head_branch": "main", "head_sha": "baseline",
               "created_at": datetime.now(timezone.utc).isoformat()}
        jobs = {"jobs": [{"name": "release" if release else "validation (watch, 0, 1)", "status": "completed",
                          "conclusion": "cancelled" if cancelled else "failure", "id": 123}]}
        log = ("Starting watch-ui-tests\nTest Case '-[GalleonaireWatchUITests.GalleonaireWatchUITests testNEWTNextNavigationAndSavedAnswer]' passed\n"
               "Test Case '-[GalleonaireWatchUITests.GalleonaireWatchUITests testPremiumStudyDeferredResumeAndExhaustion]' failed\nStarting watch-summary\n")
        def git(*args):
            if args[0] == "show":
                return "log.info(event)" if args[1].startswith("baseline:") else "changed driver" if driver_change else "log.notice(event)"
            if args[0] == "diff": return "\n".join(names + (["Apple/App/GameView.swift"] if unrelated else []))
            return "old" if args[1].startswith("baseline:") else "unreviewed" if wrong_blob else "new"
        reuse_validation.verified_study_followup.cache_clear()
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary); (root / "Docs").mkdir()
            (root / "Docs/Release-Request.json").write_text(json.dumps(request))
            with patch.object(reuse_validation, "ROOT", root), patch.object(reuse_validation, "api", side_effect=[run, jobs]), \
                 patch.object(reuse_validation, "git", side_effect=git), patch.object(reuse_validation, "completed_job_log", return_value=log):
                return reuse_validation.verified_study_followup("watch")

    def test_study_followup_retains_only_completed_unaffected_scenarios(self):
        self.assertEqual(self.study_followup(), ["testNEWTNextNavigationAndSavedAnswer"])
        self.assertEqual(self.study_followup(cancelled=True), [])

    def test_study_followup_rejects_unrelated_or_unreviewed_changes(self):
        with self.assertRaises(ValueError): self.study_followup(wrong_blob=True)
        with self.assertRaises(ValueError): self.study_followup(unrelated=True)

    def test_combined_release_retains_only_its_passed_device_checks(self):
        self.assertEqual(self.study_followup(release=True, coordinator=True), ["testNEWTNextNavigationAndSavedAnswer"])

    def test_logging_followup_rejects_a_speech_driver_change(self):
        with self.assertRaises(ValueError): self.study_followup(release=True, coordinator=True, driver_change=True)

    def test_reviewed_lifecycle_keeps_only_nonstudy_passes_and_exact_scope(self):
        self.assertEqual(self.study_followup(release=True, coordinator=True, driver_change=True, reviewed_lifecycle=True),
                         ["testNEWTNextNavigationAndSavedAnswer"])
        with self.assertRaises(ValueError):
            self.study_followup(coordinator=True, driver_change=True, reviewed_lifecycle=True, wrong_blob=True)
        with self.assertRaises(ValueError):
            self.study_followup(coordinator=True, driver_change=True, reviewed_lifecycle=True, unrelated=True)

    def test_stage_corrections_do_not_change_other_stage_evidence(self):
        request = {"verifiedTestHarnessCorrections": ["phone-change"],
                   "verifiedTestHarnessCorrectionsByStage": {"watch": ["watch-change"]}}
        self.assertEqual(reuse_validation.test_corrections(request, "watch"), ["watch-change"])
        self.assertEqual(reuse_validation.test_corrections(request, "phone"), ["phone-change"])
        self.assertEqual(reuse_validation.test_corrections({}, "phone"), [])

    def test_device_evidence_cannot_cross_from_tablet_to_failed_phone(self):
        log = ("Starting iphone-ui-tests\nTest Case '-[Tests.Tests study]' failed\nStarting iphone-summary\n"
               "Starting ipad-ui-tests\nTest Case '-[Tests.Tests study]' passed\nStarting ipad-summary\n")
        self.assertEqual(passed_focused_tests(reuse_validation.device_test_log(log, "iPhone"), "Tests", ["study"]), [])
        self.assertEqual(passed_focused_tests(reuse_validation.device_test_log(log, "iPad"), "Tests", ["study"]), ["study"])

    def test_device_evidence_requires_one_completed_unambiguous_section(self):
        self.assertEqual(reuse_validation.device_test_log("Starting ipad-ui-tests", "iPad"), "")
        self.assertEqual(reuse_validation.device_test_log("Starting ipad-summary\nStarting ipad-ui-tests", "iPad"), "")
        self.assertEqual(reuse_validation.device_test_log("Starting ipad-ui-tests\nStarting ipad-ui-tests\nStarting ipad-summary", "iPad"), "")

    def statistics_followup(self, paths=None, wrong_blob=False, failed_exam=False):
        corrections = [{"path": name, "baselineBlob": "old", "currentBlob": "new"} for name in
            ["Apple/App/StatisticsView.swift", "Apple/UITests/GalleonaireUITests.swift"]]
        request = {"statisticsFollowupRun": 56, "verifiedStatisticsCorrections": corrections}
        run = {"path": ".github/workflows/testflight.yml", "head_branch": "main", "head_sha": "baseline",
               "created_at": datetime.now(timezone.utc).isoformat()}
        jobs = {"jobs": [{"name": "validation (phone, 0, 1)", "status": "completed", "conclusion": "cancelled", "id": 123}]}
        tests = ["testExamEntryNeutralAnswersSubmissionAndReview", "testNEWTNextNavigationAndSavedAnswer"]
        log = "\n".join(f"Test Case '-[GalleonaireUITests.GalleonaireUITests {name}]' passed" for name in tests)
        if failed_exam: log += f"\nTest Case '-[GalleonaireUITests.GalleonaireUITests {tests[0]}]' failed"
        def git(*args):
            if args[0] == "diff": return "\n".join(paths if paths is not None else [item["path"] for item in corrections])
            return "old" if args[1].startswith("baseline:") else "unreviewed" if wrong_blob else "new"
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "Docs").mkdir()
            (root / "Docs/Release-Request.json").write_text(json.dumps(request))
            with patch.object(reuse_validation, "ROOT", root), patch.object(reuse_validation, "api", side_effect=[run, jobs]), \
                 patch.object(reuse_validation, "git", side_effect=git), patch.object(reuse_validation.subprocess, "check_output", return_value=log):
                return reuse_validation.verified_statistics_followup("phone")

    def test_statistics_followup_retains_only_completed_passing_exam_scenarios(self):
        self.assertTrue(self.statistics_followup())
        with self.assertRaises(ValueError): self.statistics_followup(failed_exam=True)

    def test_statistics_followup_rejects_unrelated_or_unreviewed_app_edits(self):
        with self.assertRaises(ValueError): self.statistics_followup(paths=["Apple/App/GameView.swift"])
        with self.assertRaises(ValueError): self.statistics_followup(wrong_blob=True)

    def test_only_successful_exact_focused_scenarios_are_reused(self):
        log = "Test Case '-[WatchTests.WatchTests first]' passed (1 seconds).\nTest Case '-[WatchTests.WatchTests second]' failed (1 seconds)."
        self.assertEqual(passed_focused_tests(log, "WatchTests", ["first", "second", "missing"]), ["first"])
        self.assertEqual(passed_focused_tests(log, "OtherTests", ["first"]), [])
        self.assertEqual(passed_focused_tests(log + "\nTest Case '-[WatchTests.WatchTests first]' failed", "WatchTests", ["first"]), [])

    def test_stage_override_keeps_other_verified_baselines(self):
        request = {"reuseValidationRun": 37, "reuseValidationRuns": {"watch": 40}}
        self.assertEqual(baseline_run(request, "watch"), 40)
        self.assertEqual(baseline_run(request, "phone-models"), 37)
        self.assertIsNone(baseline_run({}, "watch"))

    def eligible(self, state="success", tree="same", created="2026-11-07T01:00:00Z", branch="main", jobs=None):
        run = {"path": ".github/workflows/testflight.yml", "head_branch": branch, "created_at": created}
        job = {"name": "validation (phone-models, 2, 4)", "status": "completed", "conclusion": state}
        return eligible(run, [job] if jobs is None else jobs, "phone-models", 2, 4, "same", tree,
                        datetime(2026, 11, 7, 3, tzinfo=timezone.utc))

    def test_same_product_success_is_reusable(self):
        self.assertIsNotNone(self.eligible())

    def test_failure_cancellation_or_changed_product_is_never_reused(self):
        for state in ["failure", "cancelled", None]:
            self.assertIsNone(self.eligible(state=state))
        self.assertIsNone(self.eligible(tree="changed"))

    def test_old_future_or_other_branch_evidence_is_rejected(self):
        for created in ["2026-11-05T01:00:00Z", "2026-11-08T01:00:00Z"]:
            self.assertIsNone(self.eligible(created=created))
        self.assertIsNone(self.eligible(branch="other"))

    def test_missing_wrong_or_duplicate_model_group_is_rejected(self):
        job = {"name": "validation (phone-models, 1, 4)", "status": "completed", "conclusion": "success"}
        self.assertIsNone(self.eligible(jobs=[]))
        self.assertIsNone(self.eligible(jobs=[job]))
        job["name"] = "validation (phone-models, 2, 4)"
        self.assertIsNone(self.eligible(jobs=[job, job]))

    def test_only_exact_reviewed_test_locator_correction_can_differ(self):
        path = "Apple/UITests/GalleonaireUITests.swift"
        correction = [{"path": path, "baselineBlob": "old", "currentBlob": "new"}]
        self.assertTrue(reviewed_test_changes({path: ("old", "new")}, correction))
        self.assertFalse(reviewed_test_changes({path: ("old", "different")}, correction))
        self.assertFalse(reviewed_test_changes({path: ("old", "new")}, []))

    def test_app_change_cannot_be_disguised_as_test_correction(self):
        path = "Apple/App/AppRootView.swift"
        self.assertFalse(reviewed_test_changes({path: ("old", "new")},
            [{"path": path, "baselineBlob": "old", "currentBlob": "new"}]))

    def test_partial_report_keeps_failed_model_failed(self):
        log = '2026-11-07T01:00:00.000Z {\n2026-11-07T01:00:00.001Z   "platform": "iOS",\n2026-11-07T01:00:00.002Z   "models": [{"passed": true}, {"passed": false}], "complete": false\n2026-11-07T01:00:00.003Z }\ntrailing log'
        report = parse_model_report('\x1b[32m' + log + '\x1b[0m')
        self.assertFalse(report["complete"])
        self.assertEqual([m["passed"] for m in report["models"]], [True, False])
        with self.assertRaises(ValueError): parse_model_report("No result was printed")
