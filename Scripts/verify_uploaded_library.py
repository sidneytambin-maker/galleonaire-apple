"""Read-only verification of the classified library in an uploaded release artifact."""
import argparse
import hashlib
import io
import json
import subprocess
import zipfile
from beta_metadata import ROOT, REPOSITORY, native_gate


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--verified-run", required=True)
    args = parser.parse_args()
    run = native_gate(args.verified_run)
    endpoint = f"repos/{REPOSITORY}/actions/runs/{args.verified_run}/artifacts"
    artifacts = json.loads(subprocess.check_output(["gh", "api", endpoint]))["artifacts"]
    name = f"galleonaire-testflight-package-{run['run_number']}"
    matches = [item for item in artifacts if item["name"] == name and not item["expired"]]
    assert len(matches) == 1, "Expected one retained signed package artifact"
    artifact = matches[0]
    raw = subprocess.check_output(["gh", "api", f"repos/{REPOSITORY}/actions/artifacts/{artifact['id']}/zip"])
    expected = (ROOT / "Apple/Sources/GalleonaireCore/Resources/library-bank.json").read_bytes()
    with zipfile.ZipFile(io.BytesIO(raw)) as outer:
        ipas = [entry for entry in outer.namelist() if entry.endswith(".ipa")]
        assert len(ipas) == 1, "Expected exactly one signed IPA"
        with zipfile.ZipFile(io.BytesIO(outer.read(ipas[0]))) as package:
            entries = [entry for entry in package.namelist() if entry.endswith("/library-bank.json")]
            assert len(entries) == 2, "Both apps must contain exactly one classified library"
            assert sum("/Watch/" in entry for entry in entries) == 1
            assert all(package.read(entry) == expected for entry in entries), "Packaged library differs from reviewed source"
    metadata = json.loads((ROOT / "Docs/TestFlight-Metadata.json").read_text(encoding="utf-8"))
    report = {"version": metadata["version"], "build": str(run["run_number"]),
              "releaseRunId": args.verified_run, "sourceCommit": run["head_sha"],
              "artifactId": artifact["id"], "questionCountPerApp": len(json.loads(expected)["questions"]),
              "phoneAndWatchLibrariesMatchReviewedSource": True,
              "librarySHA256": hashlib.sha256(expected).hexdigest(),
              "note": "The classified library includes every unique Classic and Study question; exam pools are subsets."}
    output = ROOT / "Artifacts/uploaded-library-verification.json"
    output.parent.mkdir(exist_ok=True)
    output.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2), flush=True)
