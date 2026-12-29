"""Use a separate internal group for the same verified owner and exact build only."""
import base64
import json
import os
from apple_accounts import Apple
from beta_metadata import ROOT, native_gate
from beta_release import checked_build, checked_groups, query
from diagnose_testflight_access import named_owner, pages

def main():
    run = native_gate(os.environ["RELEASE_RUN_ID"])
    metadata = json.loads((ROOT / "Docs/TestFlight-Metadata.json").read_text())
    apple = Apple(base64.b64decode(os.environ["APP_STORE_CONNECT_KEY_BASE64"], validate=True),
                  os.environ["APP_STORE_CONNECT_KEY_ID"], os.environ["APP_STORE_CONNECT_ISSUER_ID"])
    app, build = checked_build(apple, run["run_number"], metadata["version"])
    owner_group, community = checked_groups(apple, app, metadata)
    holders = [u for u in pages(apple, "users?limit=200") if named_owner(u) and
               "ACCOUNT_HOLDER" in u["attributes"].get("roles", [])]
    assert len(holders) == 1
    address = (holders[0]["attributes"].get("username") or "").strip().casefold()
    testers = [t for t in pages(apple, "betaGroups/" + owner_group + "/betaTesters?limit=200")
               if named_owner(t) and address and (t["attributes"].get("email") or "").strip().casefold() == address]
    assert len(testers) == 1 and testers[0]["attributes"].get("state") in {"ACCEPTED", "INSTALLED"}
    tester = testers[0]["id"]
    d = apple.request("GET", "builds/" + build + "/buildBetaDetail")["data"]["attributes"]
    assert d.get("internalBuildState") == "IN_BETA_TESTING"
    direct = pages(apple, "betaTesters/" + tester + "/builds?limit=200")
    assert any(b["id"] == build for b in direct)
    group_name = "Owner Direct Testing"
    groups = [g for g in pages(apple, query("betaGroups", app=app)) if g["attributes"]["name"] == group_name]
    assert len(groups) <= 1
    if not groups:
        g = apple.request("POST", "betaGroups", {"data": {"type": "betaGroups",
            "attributes": {"name": group_name, "isInternalGroup": True,
                           "hasAccessToAllBuilds": False, "feedbackEnabled": True},
            "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]
    else:
        g = groups[0]
    assert g["attributes"].get("isInternalGroup") is True
    assert g["attributes"].get("hasAccessToAllBuilds") is False
    assert not g["attributes"].get("publicLinkEnabled")
    gid = g["id"]
    assert apple.request("GET", "betaGroups/" + gid + "/app")["data"]["id"] == app
    base = "betaGroups/" + gid
    members = pages(apple, base + "/betaTesters?limit=200")
    builds = pages(apple, base + "/builds?limit=200")
    assert all(t["id"] == tester for t in members)
    assert all(b["id"] == build for b in builds)
    if not members:
        apple.request("POST", base + "/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": tester}]})
    if not builds:
        apple.request("POST", base + "/relationships/builds", {"data": [{"type": "builds", "id": build}]})
    assert [t["id"] for t in pages(apple, base + "/betaTesters?limit=200")] == [tester]
    assert [b["id"] for b in pages(apple, base + "/builds?limit=200")] == [build]
    for group in [owner_group, community]:
        assert any(b["id"] == build for b in pages(apple, "betaGroups/" + group + "/builds?limit=200"))
    print(json.dumps({"ownerOnlyGroupVerified": True, "groupName": group_name, "buildNumber": str(run["run_number"]),
                      "oneExistingOwner": True, "onlyTargetBuild": True, "publicLink": False,
                      "existingGroupsPreserved": True, "deviceVisibilityVerified": False}), flush=True)

if __name__ == "__main__":
    main()
