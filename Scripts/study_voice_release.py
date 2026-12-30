"""Limit this follow-up to the reviewed Home and speech delta from signed build 86."""
import argparse
import json
import os
from pathlib import Path

from reuse_validation import ROOT, git, api

BASE = "c104956c7e972be57ae5641e527b8dfadd79c295"
RUN = 52774329697
ALLOWED = {
    "Apple/App/GameView.swift", "Apple/App/StudyFeedbackCoordinator.swift",
    "Apple/UITests/GalleonaireUITests.swift", "Docs/Release-Request.json",
    "Docs/TestFlight-Metadata.json", ".github/workflows/testflight.yml",
    "Scripts/ci.py", "Scripts/study_voice_release.py", "Scripts/codemagic_case.py",
    "codemagic.yaml",
}


def scope():
    request = json.loads((ROOT / "Docs/Release-Request.json").read_text())
    if request.get("studyVoiceFollowup") != RUN or request.get("revision") != 35:
        return
    release = api(f"actions/runs/{RUN}")
    if (release["head_sha"], release["head_branch"], release["path"], release["conclusion"],
            release["run_number"]) != (BASE, "main", ".github/workflows/testflight.yml", "success", 86):
        raise ValueError("Signed Study baseline is not verified")
    git("merge-base", "--is-ancestor", BASE, "HEAD")
    paths = set(git("diff", "--name-only", BASE, "HEAD").splitlines())
    if paths - ALLOWED:
        raise ValueError("Unexpected delta from build 86: " + str(sorted(paths - ALLOWED)))
    evidence = dict(baseline=RUN, commit=BASE, changed=sorted(paths), current=git("rev-parse", "HEAD"),
                    reused="Unchanged question bank, Swift core and previous unaffected scenarios",
                    required="iPhone Home and Study voice smoke, fresh iOS and embedded Watch signing checks")
    output = ROOT / "Artifacts"
    output.mkdir(exist_ok=True)
    (output / "voice-scope.json").write_text(json.dumps(evidence, indent=2))
    with open(os.environ["GITHUB_OUTPUT"], "a") as stream:
        print("voice=true", file=stream)


def native():
    import ci
    ci.select_xcode()
    ci.run("xcode-version", ["xcodebuild", "-version"])
    ci.run("generate-project", ["xcodegen", "generate", "--spec", "Apple/project.yml", "--project", "Apple"])
    command = ["xcodebuild", "-project", "Apple/Galleonaire.xcodeproj", "CODE_SIGNING_ALLOWED=NO"]
    ci.test_ui("iPhone", "Galleonaire", "iOS", "iPhone", command, voice_home=True)
    summary = json.loads((ci.ARTIFACTS / "iphone-summary.log").read_text())
    if (summary["passedTests"], summary["totalTestCount"], summary["result"]) != (1, 1, "Passed"):
        raise ValueError("One successful Study and Home test required")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--scope", action="store_true")
    mode.add_argument("--native", action="store_true")
    if parser.parse_args().scope:
        scope()
    else:
        native()
