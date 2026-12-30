"""Read the exact uploaded release's Apple state without changing distribution."""
import argparse
import base64
from datetime import datetime, timezone
import json
import os
from apple_accounts import Apple
from beta_metadata import ROOT, native_gate
from beta_release import checked_build, checked_groups
from complete_testflight import availability_snapshot

parser = argparse.ArgumentParser()
parser.add_argument("--verified-run", required=True)
args = parser.parse_args()
run = native_gate(args.verified_run)
metadata = json.loads((ROOT / "Docs/TestFlight-Metadata.json").read_text())
apple = Apple(base64.b64decode(os.environ["APP_STORE_CONNECT_KEY_BASE64"], validate=True),
              os.environ["APP_STORE_CONNECT_KEY_ID"], os.environ["APP_STORE_CONNECT_ISSUER_ID"])
report = {"version": metadata["version"], "buildNumber": str(run["run_number"]),
          "releaseRunId": args.verified_run, "readAt": datetime.now(timezone.utc).isoformat()}
try:
    app_id, build_id = checked_build(apple, run["run_number"], metadata["version"])
except ValueError as error:
    if str(error) not in {"The exact release build has not appeared in Apple processing yet",
                          "The exact release build is still processing"}:
        raise
    report.update(processingState="PENDING", availableForTesting=False, detail=str(error))
else:
    report.update(app=app_id, build=build_id, processingState="VALID")
    report.update(availability_snapshot(apple, app_id, build_id, run["run_number"], metadata))
    groups = checked_groups(apple, app_id, metadata)
    report["groups"] = [{"name": name, "id": group,
        "containsBuild": any(item["id"] == build_id for item in
            apple.request("GET", "betaGroups/" + group + "/relationships/builds")["data"])}
        for name, group in zip([metadata["internalGroup"], metadata["externalGroup"]], groups)]
    # Build 87 received ANOTHER_BUILD_IN_REVIEW. Observe the previous
    # submission directly, without expiring it or changing either group.
    if (str(args.verified_run) == "52784179460" and report["buildNumber"] == "87"
            and report["version"] == "1.2.1" and not report["betaReviewState"]
            and report["externalBuildState"] == "READY_FOR_BETA_SUBMISSION"):
        from beta_release import query
        _, previous = checked_build(apple, 86, "1.2.1")
        earlier = apple.request("GET", query("betaAppReviewSubmissions", build=previous))["data"]
        report["build86Review"] = earlier[0]["attributes"]["betaReviewState"] if len(earlier) == 1 else None
output = ROOT / "Artifacts/testflight-read-only-status.json"
output.parent.mkdir(exist_ok=True)
output.write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report, indent=2), flush=True)
