"""Single simulator diagnostic. Never issues release evidence or signs builds."""
import argparse
import json
import subprocess

import ci

CASES = {
    "Study": "testAStudySpeechSettingsAndRecovery",
    "Resume": "testLibraryStudyResumeAndFinish",
    "Deferred": "testPremiumStudyDeferredResumeAndExhaustion",
    "Classic": "testSupportedModelClassicExamAndStatisticsSmoke",
    "OWL": "testExamEntryNeutralAnswersSubmissionAndReview",
    "NEWT": "testNEWTNextNavigationAndSavedAnswer",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("device", choices=["iPhone", "iPad", "Watch"])
    parser.add_argument("scenario", choices=CASES)
    args = parser.parse_args()
    watch = args.device == "Watch"
    scheme = "GalleonaireWatch" if watch else "Galleonaire"
    platform = "watchOS" if watch else "iOS"
    suite = scheme + "UITests"
    case = CASES[args.scenario]
    ci.select_xcode()
    ci.run("xcode-version", ["xcodebuild", "-version"])
    # Reject a mismatched image before allowing a large runtime download.
    inventory = json.loads(subprocess.check_output(
        ["xcrun", "simctl", "list", "runtimes", "--json"]))
    matches = ci.runtime_candidates(inventory["runtimes"], platform, ci.native_configuration())
    if not any(len(runtime["supportedDeviceTypes"]) >= 2 for runtime in matches):
        raise RuntimeError(f"No matching preinstalled {platform} runtime")
    ci.run("generate-project", ["xcodegen", "generate", "--spec", "Apple/project.yml", "--project", "Apple"])
    device = ci.simulator(platform, "Apple Watch" if watch else args.device)
    result = ci.ARTIFACTS / f"{args.device}.xcresult"
    ci.run("simulator-boot", ["xcrun", "simctl", "bootstatus", device, "-b"])
    try:
        ci.run("selected-case", [
            "xcodebuild", "-project", "Apple/Galleonaire.xcodeproj", "-scheme", scheme,
            "-destination", "id=" + device, "-parallel-testing-enabled", "NO",
            "-resultBundlePath", str(result), "CODE_SIGNING_ALLOWED=NO",
            "test", f"-only-testing:{suite}/{suite}/{case}",
        ])
        ci.run("case-summary", ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(result)])
        summary = json.loads((ci.ARTIFACTS / "case-summary.log").read_text())
        if summary.get("passedTests") != 1 or summary.get("totalTestCount") != 1 or summary.get("result") != "Passed":
            raise RuntimeError("Expected exactly one passing test")
    finally:
        subprocess.run(["xcrun", "simctl", "shutdown", device], capture_output=True)
        if result.exists():
            subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(result),
                            "--output-path", str(ci.ARTIFACTS / (args.device + "-attachments"))], check=False)


if __name__ == "__main__":
    main()
