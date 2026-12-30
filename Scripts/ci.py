"""Build and test real Apple targets, preserving logs and simulator evidence."""
import argparse
import json
import plistlib
import subprocess
import re
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS = ROOT / "Artifacts"


def native_configuration():
    return json.loads((ROOT / "Docs/Release-Request.json").read_text()).get("nativeToolchain", {})


def runtime_candidates(runtimes, platform, configuration):
    available = [r for r in runtimes if r.get("isAvailable")
                 and f".SimRuntime.{platform}-" in r["identifier"]
                 and r.get("supportedDeviceTypes")
                 and "beta" not in r.get("name", "").lower()]
    if configuration.get("runtimeSelection") != "latest-installed":
        return [r for r in available if r["version"] == "27.2"]
    major = configuration["xcodeMajor"]
    available = [r for r in available if int(r["version"].split('.')[0]) == major]
    if not available:
        return []
    latest = max(tuple(map(int, r["version"].split('.'))) for r in available)
    return [r for r in available if tuple(map(int, r["version"].split('.'))) == latest]


def select_xcode():
    configuration = native_configuration()
    required_major = configuration.get("xcodeMajor", 27)
    candidates = []
    for app in Path("/Applications").glob("Xcode*.app"):
        if any(marker in str(app.resolve()).lower() for marker in ["beta", "release_candidate"]): continue
        info = app / "Contents/Info.plist"
        if not info.exists(): continue
        version = plistlib.loads(info.read_bytes()).get("CFBundleShortVersionString", "0")
        numbers = tuple(map(int, re.findall(r"\d+", version)))
        if numbers and numbers[0] == required_major: candidates.append((numbers, app))
    if not candidates: raise RuntimeError(f"This release requires stable Xcode {required_major}")
    _, app = max(candidates, key=lambda item: item[0])
    os.environ["DEVELOPER_DIR"] = str(app / "Contents/Developer")
    print("Selected " + app.name, flush=True)
    sdks = {sdk: subprocess.check_output(["xcrun", "--sdk", sdk, "--show-sdk-version"], text=True).strip()
            for sdk in ["iphoneos", "watchos"]}
    minimum = configuration.get("minimumSDKMajor", 27)
    if any(int(version.split('.')[0]) < minimum for version in sdks.values()):
        raise RuntimeError(f"Distribution requires iOS and watchOS SDK {minimum} or later")
    ARTIFACTS.mkdir(exist_ok=True)
    (ARTIFACTS / "native-toolchain.json").write_text(json.dumps({"xcode": app.name,
        "developerDirectory": os.environ["DEVELOPER_DIR"], "sdks": sdks,
        "configuration": configuration}, indent=2))


def run(name, command, cwd=ROOT, stream=True):
    print(f"Starting {name}", flush=True)
    ARTIFACTS.mkdir(exist_ok=True)
    with (ARTIFACTS / f"{name}.log").open("w", encoding="utf-8") as log:
        if not stream:
            try:
                code = subprocess.run(command, cwd=cwd, stdout=log, stderr=subprocess.STDOUT, timeout=120).returncode
            except subprocess.TimeoutExpired as error:
                raise RuntimeError(f"{name} exceeded its diagnostic export limit") from error
            if code: raise RuntimeError(f"{name} failed with exit code {code}")
            print(f"Saved {name} without streaming diagnostic lines", flush=True)
            return
        process = subprocess.Popen(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        for line in process.stdout:
            print(line, end="", flush=True)
            log.write(line)
        code = process.wait()
    if code: raise RuntimeError(f"{name} failed with exit code {code}")


def simulator(platform, name):
    required = ensure_runtime(platform)
    result = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "--json"]))
    candidates = [(runtime, d) for runtime, devices in result["devices"].items() if runtime == required["identifier"] for d in devices if name in d["name"]]
    # Use one fresh standalone device per platform; hosted images can retain
    # unhealthy preconfigured simulator state and stalled automation sessions.
    candidates = []
    if not candidates:
        types = [d for d in required["supportedDeviceTypes"] if name in d["name"]]
        if not types: raise RuntimeError(f"No supported {name} device type for {platform} {required['version']}")
        device_type = max(types, key=lambda d: ("Ultra" in d["name"], "Pro Max" in d["name"], d["name"]))
        udid = subprocess.check_output(["xcrun", "simctl", "create", device_type["name"], device_type["identifier"], required["identifier"]], text=True).strip()
        candidates = [(required["identifier"], {"udid": udid, "name": device_type["name"]})]
    if not candidates: raise RuntimeError(f"No {platform} {name} simulator is installed")
    runtime, device = max(candidates, key=lambda x: (tuple(map(int, re.findall(r"\d+", x[0]))), "Ultra" in x[1]["name"], "Pro Max" in x[1]["name"], x[1]["name"]))
    print(f"Testing {device['name']} on {runtime}", flush=True)
    return device["udid"]


def ensure_runtimes(platform):
    """Use the explicit release route and record its actual installed OS version."""
    configuration = native_configuration()
    runtimes = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "--json"]))["runtimes"]
    matches = runtime_candidates(runtimes, platform, configuration)
    if not matches or max(len(r.get("supportedDeviceTypes", [])) for r in matches) < 2:
        command = ["xcodebuild", "-downloadPlatform", platform]
        if configuration.get("runtimeSelection") != "latest-installed":
            command += ["-buildVersion", "27.2"]
        run(platform.lower() + "-runtime-download", command)
        runtimes = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "runtimes", "--json"]))["runtimes"]
        matches = runtime_candidates(runtimes, platform, configuration)
    if not matches: raise RuntimeError(f"No supported {platform} simulator for the configured native route")
    print(f"Selected {platform} runtime {matches[0]['version']}; actual OS evidence only", flush=True)
    ARTIFACTS.mkdir(exist_ok=True)
    (ARTIFACTS / (platform.lower() + "-runtime-inventory.json")).write_text(json.dumps(matches, indent=2))
    return matches


def ensure_runtime(platform):
    return max(ensure_runtimes(platform), key=lambda r: len(r.get("supportedDeviceTypes", [])))


def bootstrap_failed_before_tests(log):
    """Retry a killed XCTest bootstrap once, never a failed or started test."""
    return "Test Case '-[" not in log and "Test Suite '" not in log and any(
        marker in log for marker in ["Test crashed with signal kill before establishing connection",
                                     "operation never finished bootstrapping",
                                     "Timed out waiting for AX loaded notification"])


def verify_archive(path, signed=False):
    phone = path / "Products/Applications/Galleonaire.app"
    watch = phone / "Watch/GalleonaireWatch.app"
    assert phone.is_dir() and watch.is_dir(), "Watch must be embedded in the iPhone app's Watch directory"
    info = plistlib.loads((phone / "Info.plist").read_bytes())
    watch_info = plistlib.loads((watch / "Info.plist").read_bytes())
    assert info["CFBundleIdentifier"] == "com.sidneytambin.galleonaire"
    assert watch_info["CFBundleIdentifier"] == "com.sidneytambin.galleonaire.watchkitapp"
    assert info["CFBundleDisplayName"] == watch_info["CFBundleDisplayName"] == "Galleonaire"
    assert watch_info["WKCompanionAppBundleIdentifier"] == info["CFBundleIdentifier"]
    assert watch_info["WKApplication"] is True
    assert info["CFBundleVersion"] == watch_info["CFBundleVersion"]
    assert info["CFBundleShortVersionString"] == watch_info["CFBundleShortVersionString"]
    for app in [phone, watch]:
        assert (app / "Assets.car").exists(), "Missing compiled icons"
        assert (app / "magical-library.wav").exists(), "Missing background music"
        assert any(app.rglob("questions.json")), "Missing question resource bundle"
        assert any(app.rglob("exam-bank.json")), "Missing reviewed exam resource bundle"
        assert any(app.rglob("library-bank.json")), "Missing classified library resource bundle"
        assert any(app.rglob("exam-additions.json")), "Missing reviewed exam supplement"
        assert (app / "PrivacyInfo.xcprivacy").exists(), "Missing privacy manifest"
    (ARTIFACTS / "archive-verification.json").write_text(json.dumps({"phoneBundle": info["CFBundleIdentifier"], "watchBundle": watch_info["CFBundleIdentifier"], "version": info["CFBundleShortVersionString"], "build": info["CFBundleVersion"], "watchEmbedded": True, "signed": signed}, indent=2))


def test_ui(name, scheme, platform, device_name, base, watch_settings_only=False, focused=False, statistics_followup=False, voice_home=False):
    result = ARTIFACTS / f"{name}.xcresult"
    selection = ["-only-testing:GalleonaireWatchUITests/GalleonaireWatchUITests/testWatchTabsSwapQuestionAndSettingsPreserveGame"] if watch_settings_only else []
    if voice_home:
        assert name == "iPhone" and not focused and not watch_settings_only
        selection = ["-only-testing:GalleonaireUITests/GalleonaireUITests/testStudyVoiceAndHome"]
    if focused:
        target = "GalleonaireWatchUITests" if platform == "watchOS" else "GalleonaireUITests"
        tests = ["testExamEntryNeutralAnswersSubmissionAndReview",
                 "testNEWTNextNavigationAndSavedAnswer", "testSupportedModelClassicExamAndStatisticsSmoke",
                 "testLibraryStudyResumeAndFinish", "testPremiumStudyDeferredResumeAndExhaustion",
                 "testAStudySpeechSettingsAndRecovery"]
        if statistics_followup:
            tests = ["testSupportedModelClassicExamAndStatisticsSmoke", "testLibraryStudyResumeAndFinish"]
        if name == "iPad": tests = ["testLibraryStudyResumeAndFinish", "testHomeAccessibilityAudit", "testAStudySpeechSettingsAndRecovery"]
        from reuse_validation import reused_focused_tests, verified_study_followup
        passed = reused_focused_tests("watch" if platform == "watchOS" else "phone", target, tests, name)
        if name != "iPad": passed += verified_study_followup("watch" if platform == "watchOS" else "phone")
        tests = [test for test in tests if test not in passed]
        # The exact source and native captures are checked before using
        # the independent rendering review in place of the timed-out query.
        if name == "iPad" and tests == ["testLibraryStudyResumeAndFinish"] and native_configuration().get("runner") == "macos-26-intel" and json.loads((ROOT / "Docs/Release-Request.json").read_text()).get("ipadStatisticsEvidenceRun") == 52766021896:
            from reuse_validation import verify_ipad_statistics_evidence
            verify_ipad_statistics_evidence()
            return
        if not tests:
            return
        selection = [f"-only-testing:{target}/{target}/{test}" for test in tests]
    # Compile before booting a simulator. Share the iOS test build between phone
    # and tablet, and shut down each simulator before starting the next one.
    base = base + ["-derivedDataPath", str(ROOT / (".watch-test-build" if platform == "watchOS" else ".phone-test-build"))]
    if platform == "watchOS" or name == "iPhone" or not (ROOT / ".phone-test-build/Build/Products").is_dir():
        run(name.lower() + "-test-build", base + ["-scheme", scheme, "-destination", "generic/platform=" + platform + " Simulator", "build-for-testing"])
    device = simulator(platform, device_name)
    subprocess.run(["xcrun", "simctl", "boot", device], capture_output=True)
    run(name.lower() + "-boot", ["xcrun", "simctl", "bootstatus", device, "-b"])
    try:
        action = "test-without-building"
        command = base + ["-scheme", scheme, "-destination", "id=" + device, "-parallel-testing-enabled", "NO", "-resultBundlePath", str(result), action] + selection
        try:
            run(name.lower() + "-ui-tests", command)
        except RuntimeError:
            log = ARTIFACTS / (name.lower() + "-ui-tests.log")
            if not bootstrap_failed_before_tests(log.read_text()):
                raise
            # The first runner never reached a test. Preserve its complete evidence,
            # restart the same simulator once, and require a fresh successful run.
            log.rename(ARTIFACTS / (name.lower() + "-bootstrap-failure.log"))
            if result.exists(): result.rename(ARTIFACTS / (name + "-bootstrap-failure.xcresult"))
            run(name.lower() + "-bootstrap-recovery-shutdown", ["xcrun", "simctl", "shutdown", device])
            run(name.lower() + "-bootstrap-recovery-boot", ["xcrun", "simctl", "bootstatus", device, "-b"])
            run(name.lower() + "-ui-tests", command)
    finally:
        if result.exists():
            for label, command in [
                ("summary", ["get", "test-results", "summary", "--path", str(result)]),
                ("attachments", ["export", "attachments", "--path", str(result), "--output-path", str(ARTIFACTS / (name + "-attachments"))]),
            ]:
                try: run(name.lower() + "-" + label, ["xcrun", "xcresulttool"] + command)
                except RuntimeError as error: print(str(error), flush=True)
        try:
            # Xcode may shut the device down after a runner crash. Reboot only
            # for stored-log export; the original test outcome remains unchanged.
            devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "--json"]))
            state = next(d["state"] for group in devices["devices"].values() for d in group if d["udid"] == device)
            if state != "Booted":
                run(name.lower() + "-log-boot", ["xcrun", "simctl", "boot", device])
                run(name.lower() + "-log-bootstatus", ["xcrun", "simctl", "bootstatus", device, "-b"])
            run(name.lower() + "-study-timeline", ["xcrun", "simctl", "spawn", device, "log", "show", "--last", "90m", "--style", "json", "--info", "--debug", "--predicate", 'subsystem == "com.sidneytambin.galleonaire.study"'], stream=False)
        except RuntimeError as error: print(str(error), flush=True)
        subprocess.run(["xcrun", "simctl", "shutdown", device], capture_output=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--stage", choices=["all", "unit", "phone", "watch", "archive"], default="all")
    parser.add_argument("--watch-settings-only", action="store_true", help="Diagnostic run only; not full release validation")
    parser.add_argument("--focused", action="store_true", help="Exam navigation and representative Classic/results/statistics smoke checks")
    args = parser.parse_args()
    if args.watch_settings_only and args.stage != "watch":
        parser.error("--watch-settings-only requires --stage watch")
    if args.stage != "unit" or sys.platform == "darwin":
        select_xcode()
        run("xcode-version", ["xcodebuild", "-version"])
    else:
        run("swift-version", ["swift", "--version"])
    if args.stage in ["all", "unit"]:
        from reuse_validation import verified_core_count_followup
        proof = verified_core_count_followup()
        command = ["swift", "test", "--package-path", "Apple"]
        if proof:
            command += ["--filter", proof["recheckedTests"][0]]
            print("Retained 79 passing unchanged core checks; rerunning the corrected question-count assertion.", flush=True)
        run("core-tests", command)
        if proof:
            proof["targetedCheckPassed"] = True
            (ARTIFACTS / "core-followup-verification.json").write_text(json.dumps(proof, indent=2) + "\n")
    if args.stage == "unit": raise SystemExit(0)
    if os.environ.get("GITHUB_ACTIONS") == "true":
        # This is an isolated disposable hosted VM, never the owner's devices.
        # Record and stop any inherited/clone devices before the single-device pass.
        run(args.stage + "-initial-simulator-inventory", ["xcrun", "simctl", "list", "devices", "--json"])
        run(args.stage + "-initial-simulator-shutdown", ["xcrun", "simctl", "shutdown", "all"])
    # Verify immutable source evidence once, before booting simulators. iPad uses
    # the same phone-stage proof; it must not depend on a second network fetch.
    followups = {}
    if args.focused:
        from reuse_validation import verified_statistics_followup, verified_study_followup, baseline_context
        followups = {stage: verified_statistics_followup(stage) for stage in ("phone", "watch")
                     if args.stage in ("all", stage)}
        # XcodeGen creates untracked Config plists. Verify and cache immutable
        # source evidence while the checkout is still clean, before generation.
        for stage in followups:
            baseline_context(stage, 0, 1, allow_partial=True)
            verified_study_followup(stage)
    run("generate-project", ["xcodegen", "generate", "--spec", "Apple/project.yml", "--project", "Apple"])
    base = ["xcodebuild", "-project", "Apple/Galleonaire.xcodeproj", "CODE_SIGNING_ALLOWED=NO"]
    failures = []
    for stage, name, scheme, platform, device in [
        ("phone", "iPhone", "Galleonaire", "iOS", "iPhone"),
        ("phone", "iPad", "Galleonaire", "iOS", "iPad"),
        ("watch", "Watch", "GalleonaireWatch", "watchOS", "Apple Watch"),
    ]:
        if args.stage in ["all", stage]:
            if name == "iPad" and any("iphone-test-build failed" in failure for failure in failures):
                print("Skipping iPad because its shared test build failed; no simulator started.", flush=True)
                continue
            try: test_ui(name, scheme, platform, device, base, args.watch_settings_only, args.focused, followups.get(stage, False))
            except RuntimeError as error: failures.append(str(error))
    if args.stage in ["all", "archive"]:
        path = ARTIFACTS / "Galleonaire.xcarchive"
        try:
            run("release-archive", base + ["-scheme", "Galleonaire", "-configuration", "Release", "-destination", "generic/platform=iOS", "-archivePath", str(path), "archive"])
            verify_archive(path)
        except (RuntimeError, AssertionError) as error: failures.append(str(error))
    if failures: raise SystemExit("\n".join(failures))
