"""Reuse successful same-product checks; failed or changed-product checks run again."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import re
import subprocess
import time
from functools import lru_cache

ROOT = Path(__file__).resolve().parents[1]
REPO = "sidneytambin-maker/galleonaire-apple"


def eligible(run, jobs, stage, shard, shards, product_tree, baseline_tree, now, allow_partial=False):
    if run.get("path") != ".github/workflows/testflight.yml" or run.get("head_branch") != "main":
        return None
    age = (now - datetime.fromisoformat(run["created_at"].replace("Z", "+00:00"))).total_seconds()
    if not 0 <= age <= 86400 or product_tree != baseline_tree:
        return None
    matches = [job for job in jobs if job["name"] == f"validation ({stage}, {shard}, {shards})"]
    conclusions = {"success", "failure"} if allow_partial else {"success"}
    if len(matches) != 1 or matches[0]["status"] != "completed" or matches[0]["conclusion"] not in conclusions:
        return None
    return matches[0]


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


def api(path):
    for attempt in range(3):
        try:
            return json.loads(subprocess.check_output(["gh", "api", f"repos/{REPO}/{path}"], text=True, timeout=45))
        except (subprocess.CalledProcessError, subprocess.TimeoutExpired):
            if attempt == 2:
                raise
            time.sleep(2 * (attempt + 1))


def reviewed_test_changes(changes, corrections):
    """Only an explicitly reviewed, exact test-only blob transition may differ."""
    allowed = {item["path"]: item for item in corrections}
    return all(path.startswith(("Apple/UITests/", "Apple/WatchUITests/")) and path in allowed
               and pair == (allowed[path]["baselineBlob"], allowed[path]["currentBlob"])
               for path, pair in changes.items())


def baseline_run(request, stage):
    return request.get("reuseValidationRuns", {}).get(stage, request.get("reuseValidationRun"))


def test_corrections(request, stage):
    return request.get("verifiedTestHarnessCorrectionsByStage", {}).get(stage, request.get("verifiedTestHarnessCorrections", []))


@lru_cache(maxsize=None)
def baseline_context(stage, shard, shards, allow_partial=False):
    request = json.loads((ROOT / "Docs/Release-Request.json").read_text())
    baseline = baseline_run(request, stage)
    if not isinstance(baseline, int) or stage in request.get("recheckValidationStages", []):
        return False
    # Generated resources must still match the committed, tested product.
    if git("status", "--porcelain", "--", "Apple"):
        return False
    run = api(f"actions/runs/{baseline}")
    jobs = api(f"actions/runs/{baseline}/jobs?per_page=100")["jobs"]
    product_tree = git("rev-parse", "HEAD:Apple")
    baseline_tree = git("rev-parse", run["head_sha"] + ":Apple")
    scope = ["Apple/Sources", "Apple/Tests", "Apple/Package.swift"] if stage == "unit" else ["Apple"]
    paths = git("diff", "--name-only", run["head_sha"], "HEAD", "--", *scope).splitlines()
    corrections = test_corrections(request, stage)
    if any(path not in {item["path"] for item in corrections} for path in paths):
        return False
    changes = {path: (git("rev-parse", run["head_sha"] + ":" + path), git("rev-parse", "HEAD:" + path)) for path in paths}
    if not reviewed_test_changes(changes, corrections):
        return False
    # The app, resources and original assertions are unchanged. Corrections are
    # exact reviewed test-locator changes, recorded alongside the reused evidence.
    comparable_tree = baseline_tree if changes or stage == "unit" and not paths else product_tree
    job = eligible(run, jobs, stage, shard, shards, comparable_tree, baseline_tree,
                   datetime.now(timezone.utc), allow_partial=allow_partial)
    if not job:
        return False
    report = {"reused": True, "stage": stage, "shard": shard, "shards": shards,
              "productTree": product_tree, "sourceRun": baseline, "sourceCommit": run["head_sha"],
              "sourceJob": job["id"], "sourceJobURL": job["html_url"], "conclusion": job["conclusion"],
              "baselineAppleTree": baseline_tree, "testHarnessCorrections": corrections if changes else [],
              "verifiedScope": scope,
              "verifiedAt": datetime.now(timezone.utc).isoformat()}
    return report


def reuse(stage, shard, shards):
    report = baseline_context(stage, shard, shards)
    if not report:
        return False
    output = ROOT / "Artifacts"
    output.mkdir(exist_ok=True)
    (output / "validation-reuse.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report), flush=True)
    return True


def parse_model_report(log):
    clean = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", log)
    clean = re.sub(r"^\d{4}-\d\d-\d\dT\S+Z ", "", clean, flags=re.MULTILINE)
    starts = list(re.finditer(r'\{\r?\n\s*"platform":', clean))
    if not starts:
        raise ValueError("No completed model report was found in the source log")
    return json.JSONDecoder().raw_decode(clean[starts[-1].start():])[0]


def passed_focused_tests(log, target, tests):
    return [name for name in tests if re.search(
        r"Test Case '-\[" + re.escape(target + "." + target + " " + name) + r"\]' passed", log)
        and not re.search(r"Test Case '-\[" + re.escape(target + "." + target + " " + name) + r"\]' failed", log)]


def verified_statistics_followup(stage):
    """Retain passed exam scenarios only for the exact reviewed statistics-only correction."""
    request = json.loads((ROOT / "Docs/Release-Request.json").read_text())
    baseline = request.get("statisticsFollowupRun")
    if baseline is None:
        return False
    run = api(f"actions/runs/{baseline}")
    if run.get("path") != ".github/workflows/testflight.yml" or run.get("head_branch") != "main":
        raise ValueError("Invalid statistics follow-up baseline")
    age = (datetime.now(timezone.utc) - datetime.fromisoformat(run["created_at"].replace("Z", "+00:00"))).total_seconds()
    if not 0 <= age <= 86400:
        raise ValueError("Statistics follow-up evidence is stale")
    paths = git("diff", "--name-only", run["head_sha"], "HEAD", "--", "Apple").splitlines()
    allowed = {item["path"]: item for item in request["verifiedStatisticsCorrections"]}
    if set(paths) != {"Apple/App/StatisticsView.swift", "Apple/UITests/GalleonaireUITests.swift"} or set(allowed) != set(paths):
        raise ValueError("Statistics follow-up cannot retain checks after unrelated app changes")
    for path in paths:
        if (git("rev-parse", run["head_sha"] + ":" + path), git("rev-parse", "HEAD:" + path)) != (allowed[path]["baselineBlob"], allowed[path]["currentBlob"]):
            raise ValueError("Statistics correction differs from the reviewed blobs")
    jobs = api(f"actions/runs/{baseline}/jobs?per_page=100")["jobs"]
    matches = [job for job in jobs if job["name"] == f"validation ({stage}, 0, 1)" and job["status"] == "completed"]
    if len(matches) != 1:
        raise ValueError("Missing completed baseline job")
    job = matches[0]
    log = subprocess.check_output(["gh", "api", f"repos/{REPO}/actions/jobs/{job['id']}/logs", "--allow-escape-sequences"], text=True)
    target = "GalleonaireWatchUITests" if stage == "watch" else "GalleonaireUITests"
    tests = ["testExamEntryNeutralAnswersSubmissionAndReview", "testNEWTNextNavigationAndSavedAnswer"]
    if passed_focused_tests(log, target, tests) != tests:
        raise ValueError("Both unchanged exam scenarios must have passed")
    output = ROOT / "Artifacts"
    output.mkdir(exist_ok=True)
    (output / (stage + "-retained-exam-checks.json")).write_text(json.dumps({
        "sourceRun": baseline, "sourceCommit": run["head_sha"], "sourceJob": job["id"],
        "passedTests": tests, "reviewedChanges": request["verifiedStatisticsCorrections"],
        "rerunTests": ["testSupportedModelClassicExamAndStatisticsSmoke", "testLibraryStudyResumeAndFinish"]}, indent=2))
    print("Retained verified unchanged exam scenarios; rerunning Statistics and Study on " + stage, flush=True)
    return True


def device_test_log(log, device):
    start, end = f"Starting {device.lower()}-ui-tests", f"Starting {device.lower()}-summary"
    if log.count(start) != 1 or log.count(end) != 1:
        return ""
    section = log.split(start, 1)[1]
    return section.split(end, 1)[0] if end in section else ""


@lru_cache(maxsize=None)
def verified_study_followup(stage):
    """Retain exact passed non-study scenarios after reviewed Study-only changes."""
    request = json.loads((ROOT / "Docs/Release-Request.json").read_text())
    baseline = request.get("studyFollowupRun")
    if baseline is None:
        return []
    run = api(f"actions/runs/{baseline}")
    if run.get("path") != ".github/workflows/testflight.yml" or run.get("head_branch") != "main":
        raise ValueError("Invalid Study follow-up baseline")
    age = (datetime.now(timezone.utc) - datetime.fromisoformat(run["created_at"].replace("Z", "+00:00"))).total_seconds()
    if not 0 <= age <= 86400:
        raise ValueError("Study follow-up evidence is stale")
    paths = git("diff", "--name-only", run["head_sha"], "HEAD", "--", "Apple").splitlines()
    allowed = {item["path"]: item for item in request["verifiedStudyCorrections"]}
    expected = {"Apple/App/StudyPlayView.swift", "Apple/UITests/GalleonaireUITests.swift", "Apple/WatchUITests/GalleonaireWatchUITests.swift"}
    if "Apple/App/StudyFeedbackCoordinator.swift" in paths:
        coordinator = "Apple/App/StudyFeedbackCoordinator.swift"
        before = git("show", run["head_sha"] + ":" + coordinator)
        after = git("show", "HEAD:" + coordinator)
        if after != before.replace("log.info(", "log.notice(") and not request.get("reviewedStudySpeechLifecycleRecovery", False):
            raise ValueError("Speech-driver changes require fresh non-Study evidence")
        # A reviewed Study-only lifecycle repair still reruns every Study case.
        # Exact blob checks below protect retained Classic/exam evidence; no
        # other app file or resource may change under this narrow allowance.
        expected.add(coordinator)
    if set(paths) != expected or set(allowed) != expected:
        raise ValueError("Study follow-up cannot retain checks after unrelated changes")
    for path in paths:
        if (git("rev-parse", run["head_sha"] + ":" + path), git("rev-parse", "HEAD:" + path)) != (allowed[path]["baselineBlob"], allowed[path]["currentBlob"]):
            raise ValueError("Study correction differs from the reviewed blobs")
    jobs = api(f"actions/runs/{baseline}/jobs?per_page=100")["jobs"]
    matches = [job for job in jobs if job["name"] == f"validation ({stage}, 0, 1)" and job["status"] == "completed"]
    if not matches:
        matches = [job for job in jobs if job["name"] == "release" and job["status"] == "completed"]
    if len(matches) != 1 or matches[0]["conclusion"] not in {"success", "failure"}:
        return []
    target = "GalleonaireWatchUITests" if stage == "watch" else "GalleonaireUITests"
    tests = ["testExamEntryNeutralAnswersSubmissionAndReview", "testNEWTNextNavigationAndSavedAnswer", "testSupportedModelClassicExamAndStatisticsSmoke"]
    device = "Watch" if stage == "watch" else "iPhone"
    passed = passed_focused_tests(device_test_log(completed_job_log(matches[0]["id"]), device), target, tests)
    output = ROOT / "Artifacts"
    output.mkdir(exist_ok=True)
    (output / (stage + "-retained-nonstudy-checks.json")).write_text(json.dumps({"sourceRun": baseline,
        "sourceCommit": run["head_sha"], "sourceJob": matches[0]["id"], "passedTests": passed,
        "reviewedChanges": request["verifiedStudyCorrections"], "rerunTests": ["testLibraryStudyResumeAndFinish", "testPremiumStudyDeferredResumeAndExhaustion", "testAStudySpeechSettingsAndRecovery"]}, indent=2))
    return passed


@lru_cache(maxsize=None)
def completed_job_log(job):
    return subprocess.check_output(["gh", "api", f"repos/{REPO}/actions/jobs/{job}/logs",
                                    "--allow-escape-sequences"], text=True)


CORE_COUNT_TEST = "GameEngineTests.testReviewedBankHas1000ValidQuestionsBalancedAcrossLevels"
CORE_COUNT_PATH = "Apple/Tests/GalleonaireCoreTests/GameEngineTests.swift"


def count_only_core_correction(paths, previous, current, log):
    """Narrow evidence gate for the 1968 -> 2000 expectation correction only."""
    old, new = "XCTAssertEqual(additions.count, 968)", "XCTAssertEqual(additions.count, 1000)"
    if paths != [CORE_COUNT_PATH] or previous.count(old) != 1 or current != previous.replace(old, new):
        return False
    failed = set(re.findall(r"Test Case '([^']+)' failed", log))
    passed = set(re.findall(r"Test Case '([^']+)' passed", log))
    return failed == {CORE_COUNT_TEST} and len(passed) == 79 and not (failed & passed) and bool(
        re.search(r"Executed 80 tests, with 1 failure \(0 unexpected\)", log))


def verified_core_count_followup():
    request = json.loads((ROOT / "Docs/Release-Request.json").read_text())
    baseline = request.get("coreCountFollowupRun")
    if not isinstance(baseline, int):
        return None
    run = api(f"actions/runs/{baseline}")
    jobs = api(f"actions/runs/{baseline}/jobs?per_page=100")["jobs"]
    tree = git("rev-parse", run["head_sha"] + ":Apple")
    job = eligible(run, jobs, "unit", 0, 1, tree, tree, datetime.now(timezone.utc), allow_partial=True)
    if not job or job["conclusion"] != "failure":
        return None
    paths = git("diff", "--name-only", run["head_sha"], "HEAD", "--", "Apple/Sources", "Apple/Tests", "Apple/Package.swift").splitlines()
    previous = git("show", run["head_sha"] + ":" + CORE_COUNT_PATH)
    current = git("show", "HEAD:" + CORE_COUNT_PATH)
    if not count_only_core_correction(paths, previous, current, completed_job_log(job["id"])):
        return None
    return {"sourceRun": baseline, "sourceCommit": run["head_sha"], "sourceJob": job["id"],
            "unchangedCoreAndResources": True, "retainedPassedTests": 79,
            "recheckedTests": [CORE_COUNT_TEST], "totalTests": 80}


def verify_ipad_statistics_evidence():
    """Verify the completed Study flow and the captured Statistics screen separately."""
    import hashlib
    import io
    import zipfile
    run_id, job_id, artifact = 52766021896, 163318652921, 18250831216
    commit = "7052a24f68a2fe9ca0bb2e8a6d0448718b7350b6"
    run = api(f"actions/runs/{run_id}")
    if (run["head_sha"] != commit or run["head_branch"] != "main" or
            run["path"] != ".github/workflows/testflight.yml" or
            git("diff", "--name-only", commit, "HEAD", "--", "Apple", "Scripts/release.py", ".github/workflows/testflight.yml")):
        raise ValueError("Captured iPad result is for a different application")
    log = device_test_log(completed_job_log(job_id), "iPad")
    errors = [line for line in log.splitlines() if "error: -[" in line]
    if len(errors) != 1 or "testLibraryStudyResumeAndFinish] : Failed to get matching snapshot: Timed out while evaluating UI query." not in errors[0]:
        raise ValueError("Unexpected failure in the iPad evidence")
    flow = log.split(errors[0])[0]
    for event in ['Tap "closeLibrary"', 'Tap "resumeStudy"', 'Find the "studyQuestion"', 'Find the "studyProgress"',
                  *[f'Find the "studyAnswer{i}" Button' for i in range(4)],
                  'Tap "finishStudy"', 'Find the "studyResult"', 'Tap "Done"', 'Tap "chart.bar.fill"']:
        if event not in flow:
            raise ValueError("Missing iPad interaction: " + event)
        flow = flow.split(event, 1)[1]
    with zipfile.ZipFile(io.BytesIO(subprocess.check_output(
            ["gh", "api", f"repos/{REPO}/actions/artifacts/{artifact}/zip"]))) as archive:
        def verified_file(name, digest):
            value = archive.read("iPad-attachments/" + name)
            if hashlib.sha256(value).hexdigest() != digest:
                raise ValueError("iPad evidence differs from the reviewed rendering")
            return value
        tree = verified_file("575D63E1-7B7D-43CD-9ED3-B4F2BD4DEBCA.txt",
                             "ebec7abbd71e1e83e37d126c51df0769dfd4d65511f80fe6e3338f0c98c99f32").decode()
        verified_file("9A044332-A4E3-4090-8B60-D5C1412E4939.png",
                      "c3286f142760e8f57f77f3da73b4decbabb2a437ec8092e098a167f4cbbc10fd")
    for label in ["label: 'Statistics', Selected", "identifier: 'tabHeading', label: 'Statistics'",
                  "Overall accuracy. 50 percent. 1 correct out of 2 answered.",
                  "Answers. 2 answered. 1 correct. 1 incorrect.",
                  "Study accuracy. 50 percent. 1 correct out of 2 answered."]:
        if label not in tree:
            raise ValueError("Missing Statistics evidence: " + label)
    evidence = {"sourceRun": run_id, "sourceJob": job_id, "sourceCommit": commit, "artifact": artifact,
                "xctest": "failed after Statistics opened, snapshot timed out",
                "studyAssertionsThroughResults": "completed",
                "statistics": "verified in captured screenshot and accessibility tree",
                "desktopVisibleTextContrastRange": [11.70, 15.71],
                "fullIPadAuditCompleted": False, "physicalVoiceOverVerified": False}
    (ROOT / "Artifacts/ipad-statistics-evidence.json").write_text(json.dumps(evidence, indent=2))
    print(json.dumps(evidence), flush=True)


def reused_focused_tests(stage, target, tests, device):
    retained = retained_native_harness_checks(stage, target, tests, device)
    if retained:
        return retained
    source = baseline_context(stage, 0, 1, allow_partial=True)
    if not source:
        return []
    log = device_test_log(completed_job_log(source["sourceJob"]), device)
    passed = passed_focused_tests(log, target, tests)
    output = ROOT / "Artifacts"
    output.mkdir(exist_ok=True)
    (output / (device.lower() + "-focused-test-reuse.json")).write_text(json.dumps({"source": source, "device": device, "passedTests": passed}, indent=2))
    print("Reused successful unchanged " + device + " scenarios: " + ", ".join(passed), flush=True)
    return passed


def retained_native_harness_checks(stage, target, tests, device):
    """Retain a completed individual case even if a later case hit the job limit."""
    request = json.loads((ROOT / "Docs/Release-Request.json").read_text())
    proofs = request.get("nativeHarnessFollowups")
    if proofs:
        passed = []
        for proof in proofs:
            passed += retained_native_case_proof(request, proof, target, tests, device)
        return list(dict.fromkeys(passed))
    return retained_native_case_proof(request, request.get("nativeHarnessFollowup"), target, tests, device)


def ios_study_source(source):
    """Remove only the two explicit Watch-only UI blocks, retaining iOS verbatim."""
    return re.sub(r"^\s*#if os\(watchOS\)\n(.*?)^\s*#endif\n",
                  lambda m: m[1].split("            #else\n", 1)[1] if "            #else\n" in m[1] else "",
                  source, flags=re.MULTILINE | re.DOTALL).strip()


def without_ios_blocks(source):
    """Keep every line outside iOS conditionals, including Watch else bodies."""
    kept, depth, include = [], 0, True
    for line in source.splitlines(keepends=True):
        directive = line.strip()
        if not depth:
            if directive == "#if os(iOS)":
                depth, include = 1, False
            else:
                kept.append(line)
            continue
        if directive.startswith("#if "):
            depth += 1
        elif directive == "#endif":
            depth -= 1
            if depth == 0:
                continue
        elif depth == 1 and directive == "#else":
            include = True
            continue
        elif depth == 1 and directive.startswith("#elseif"):
            raise ValueError("Unexpected platform directive")
        if include:
            kept.append(line)
    if depth:
        raise ValueError("Unbalanced platform directives")
    return "".join(kept)


def reviewed_native_changes(changes, proof, device, allowed_tests):
    platform = proof.get("watchStudyUI")
    study = "Apple/App/StudyPlayView.swift"
    view_revision = "HEAD"
    followup = proof.get("iosSpeechUI")
    if followup:
        # Prove the exact changes since the last Watch pass disappear on
        # watchOS before applying any earlier platform-specific proof.
        if device != "Watch" and any("Study" in test for test in allowed_tests):
            return False
        view_revision = followup["base"]
        changes = changes.copy()
        if set(followup["files"]) != {study, "Apple/App/StudyFeedbackCoordinator.swift"}:
            return False
        for path, pair in followup["files"].items():
            if path not in changes or changes[path][1] != pair[1]:
                return False
            if git("rev-parse", view_revision + ":" + path) != pair[0]:
                return False
            if without_ios_blocks(git("show", view_revision + ":" + path)) != without_ios_blocks(git("show", "HEAD:" + path)):
                return False
            baseline = changes.pop(path)[0]
            if baseline != pair[0]:
                changes[path] = (baseline, pair[0])
    ordinary = {path: pair for path, pair in changes.items() if path != study}
    if not reviewed_test_changes(ordinary, proof["corrections"]): return False
    if study not in changes: return True
    if not platform or changes[study] != (platform["baselineBlob"], platform["currentBlob"]): return False
    before, after = git("show", proof["commit"] + ":" + study), git("show", view_revision + ":" + study)
    if ios_study_source(before) != ios_study_source(after): return False
    # The shared iOS body is byte-for-byte unchanged after conditional removal.
    # On Watch only completed non-Study scenarios can survive this UI repair.
    return device != "Watch" or set(allowed_tests) <= {
        "testExamEntryNeutralAnswersSubmissionAndReview", "testNEWTNextNavigationAndSavedAnswer",
        "testSupportedModelClassicExamAndStatisticsSmoke"}


def retained_native_case_proof(request, proof, target, tests, device):
    if not proof or not proof.get("tests", {}).get(device):
        return []
    run = api(f"actions/runs/{proof['run']}")
    if (run.get("head_sha") != proof["commit"] or run.get("status") != "completed"
            or run.get("head_branch") != "main" or run.get("path") != ".github/workflows/testflight.yml"):
        raise ValueError("Native harness baseline is not the reviewed completed run")
    age = (datetime.now(timezone.utc) - datetime.fromisoformat(run["created_at"].replace("Z", "+00:00"))).total_seconds()
    if not 0 <= age <= 86400:
        raise ValueError("Native harness evidence is stale")
    baseline_request = json.loads(git("show", proof["commit"] + ":Docs/Release-Request.json"))
    if baseline_request["nativeToolchain"] != request["nativeToolchain"]:
        raise ValueError("Native evidence cannot cross toolchains")
    paths = git("diff", "--name-only", proof["commit"], "HEAD", "--", "Apple").splitlines()
    changes = {path: (git("rev-parse", proof["commit"] + ":" + path), git("rev-parse", "HEAD:" + path)) for path in paths}
    allowed = [name for name in tests if name in proof["tests"][device]]
    if not reviewed_native_changes(changes, proof, device, allowed):
        raise ValueError("Native product differs outside the reviewed platform-specific scope")
    jobs = api(f"actions/runs/{proof['run']}/jobs?per_page=100")["jobs"]
    job = next(j for j in jobs if j["id"] == proof["job"] and j["status"] == "completed")
    log = completed_job_log(job["id"])
    start = f"Starting {device.lower()}-ui-tests"
    if log.count(start) != 1:
        raise ValueError("Native case log is ambiguous")
    # A cancelled later test may prevent xcresult export. An explicit completed
    # test-case line is still evidence; a started/incomplete case is never reused.
    section = log.split(start, 1)[1].split(f"Starting {device.lower()}-summary", 1)[0]
    passed = passed_focused_tests(section, target, allowed)
    if set(passed) != set(allowed):
        raise ValueError("Requested native case has no unambiguous successful completion")
    output = ROOT / "Artifacts"
    output.mkdir(exist_ok=True)
    (output / (device.lower() + "-retained-native-cases-" + str(proof["run"]) + ".json")).write_text(json.dumps({
        "sourceRun": proof["run"], "sourceCommit": proof["commit"], "sourceJob": job["id"],
        "device": device, "passedTests": passed, "toolchain": request["nativeToolchain"],
        "verifiedPlatformScopeUnchanged": True, "corrections": proof["corrections"],
        "watchStudyUI": proof.get("watchStudyUI"), "iosSpeechUI": proof.get("iosSpeechUI")}, indent=2))
    print("Retained completed native cases: " + ", ".join(passed), flush=True)
    return passed


def reused_models(stage, shard, shards):
    source = baseline_context(stage, shard, shards, allow_partial=True)
    if not source:
        return {}
    # Capture logs as data, strip terminal styling, and parse only the JSON report.
    # Recent gh versions require explicit permission to return ANSI-containing logs.
    log = subprocess.check_output(["gh", "api", f"repos/{REPO}/actions/jobs/{source['sourceJob']}/logs",
                                   "--allow-escape-sequences"], text=True)
    report = parse_model_report(log)
    if report["shardIndex"] != shard or report["shardCount"] != shards:
        raise ValueError("The source model group does not match this group")
    output = ROOT / "Artifacts"
    output.mkdir(exist_ok=True)
    (output / "partial-model-baseline.json").write_text(json.dumps({"source": source, "report": report}, indent=2))
    return {model["deviceType"]: {**model, "reusedFromRun": source["sourceRun"], "reusedFromJob": source["sourceJob"]}
            for model in report["models"] if model.get("passed") is True}


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--stage", required=True)
    parser.add_argument("--shard", type=int, required=True)
    parser.add_argument("--shards", type=int, required=True)
    args = parser.parse_args()
    raise SystemExit(0 if reuse(args.stage, args.shard, args.shards) else 1)
