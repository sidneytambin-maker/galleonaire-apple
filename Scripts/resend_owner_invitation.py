"""Resend an invitation only to Galleonaire's existing verified internal owner."""
import base64
import json
import os
from apple_accounts import Apple
from beta_metadata import ROOT, native_gate
from beta_release import checked_build, checked_groups
from diagnose_testflight_access import named_owner, pages

def main():
    run = native_gate(os.environ["RELEASE_RUN_ID"])
    metadata = json.loads((ROOT / "Docs/TestFlight-Metadata.json").read_text())
    apple = Apple(base64.b64decode(os.environ["APP_STORE_CONNECT_KEY_BASE64"], validate=True),
                  os.environ["APP_STORE_CONNECT_KEY_ID"], os.environ["APP_STORE_CONNECT_ISSUER_ID"])
    app_id, build_id = checked_build(apple, run["run_number"], metadata["version"])
    owner_group = checked_groups(apple, app_id, metadata)[0]
    owners = [u for u in pages(apple, "users?limit=200") if named_owner(u) and
              "ACCOUNT_HOLDER" in u["attributes"].get("roles", [])]
    assert len(owners) == 1
    address = (owners[0]["attributes"].get("username") or "").strip().casefold()
    testers = [t for t in pages(apple, "betaGroups/" + owner_group + "/betaTesters?limit=200")
               if named_owner(t) and address and (t["attributes"].get("email") or "").strip().casefold() == address]
    assert len(testers) == 1 and testers[0]["attributes"].get("state") in {"ACCEPTED", "INSTALLED"}
    tester_id = testers[0]["id"]
    linked = pages(apple, "betaTesters/" + tester_id + "/builds?limit=200")
    assert any(b["id"] == build_id for b in linked)
    d = apple.request("GET", "builds/" + build_id + "/buildBetaDetail")["data"]["attributes"]
    assert d.get("internalBuildState") == "IN_BETA_TESTING"
    result = {"build": str(run["run_number"]), "ownerVerified": True,
              "internalState": d.get("internalBuildState"), "externalState": d.get("externalBuildState")}
    try:
        response = apple.request("POST", "betaTesterInvitations", {"data": {
            "type": "betaTesterInvitations", "relationships": {
                "app": {"data": {"type": "apps", "id": app_id}},
                "betaTester": {"data": {"type": "betaTesters", "id": tester_id}}
            }}})
        result["invitationAccepted"] = bool(response and response.get("data", {}).get("type") == "betaTesterInvitations")
    except RuntimeError as error:
        result["invitationAccepted"] = False
        result["errors"] = [{"status": e.get("status"), "code": e.get("code")} for e in json.loads(str(error))]
    print(json.dumps(result), flush=True)

if __name__ == "__main__":
    main()
