"""One-time, approved app-specific reset of the existing owner's TestFlight enrolment."""
import base64
import json
import os
import time
from apple_accounts import Apple
from beta_metadata import ROOT, native_gate
from beta_release import checked_build, checked_groups, query
from diagnose_testflight_access import named_owner, pages

def errors(exc):
    try:
        return [{"status": e.get("status"), "code": e.get("code")} for e in json.loads(str(exc))]
    except (ValueError, TypeError):
        return [{"type": type(exc).__name__}]

def write(report):
    path = ROOT / "Artifacts/testflight-owner-reset.json"
    path.parent.mkdir(exist_ok=True)
    path.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2), flush=True)

def main():
    run = native_gate(os.environ["RELEASE_RUN_ID"])
    metadata = json.loads((ROOT / "Docs/TestFlight-Metadata.json").read_text())
    apple = Apple(base64.b64decode(os.environ["APP_STORE_CONNECT_KEY_BASE64"], validate=True),
                  os.environ["APP_STORE_CONNECT_KEY_ID"], os.environ["APP_STORE_CONNECT_ISSUER_ID"])
    app, target = checked_build(apple, run["run_number"], metadata["version"])
    assert app == "6811170867" and str(run["run_number"]) == "68"
    owner_group, community = checked_groups(apple, app, metadata)
    holders = [u for u in pages(apple, "users?limit=200") if named_owner(u) and
               "ACCOUNT_HOLDER" in u["attributes"].get("roles", [])]
    assert len(holders) == 1
    addr = (holders[0]["attributes"].get("username") or "").strip().casefold()
    assert addr
    def match(t):
        return named_owner(t) and (t["attributes"].get("email") or "").strip().casefold() == addr
    def members(g):
        return pages(apple, "betaGroups/" + g + "/betaTesters?limit=200")
    def relation(g):
        return "betaGroups/" + g + "/relationships/betaTesters"
    def matching(g):
        return [t for t in members(g) if match(t)]
    named = matching(owner_group)
    assert len(named) == 1
    old = named[0]["id"]
    assert named[0]["attributes"].get("state") in {"ACCEPTED", "INSTALLED"}
    group_ids = [g["id"] for g in pages(apple, "betaTesters/" + old + "/betaGroups?limit=200")]
    relevant = [g for g in pages(apple, query("betaGroups", app=app)) if g["id"] in group_ids]
    assert owner_group in [g["id"] for g in relevant]
    assert all(g["attributes"].get("isInternalGroup") is True for g in relevant)
    group_ids = [g["id"] for g in relevant]
    assert all(g["attributes"]["name"] in {"Owner Testing", "Owner Direct Testing"} for g in relevant)
    before_community = {t["id"] for t in members(community)}
    assert old not in before_community
    direct = [b for b in pages(apple, "betaTesters/" + old + "/builds?limit=200")
              if apple.request("GET", "builds/" + b["id"] + "/app")["data"]["id"] == app
              and b["attributes"].get("expired") is False and b["attributes"].get("processingState") == "VALID"]
    assert any(b["id"] == target for b in direct)
    assert apple.request("GET", "builds/" + target + "/buildBetaDetail")["data"]["attributes"].get("internalBuildState") == "IN_BETA_TESTING"
    report = {"buildNumber": "68", "onlyNamedVerifiedOwner": True, "previousGroupCount": len(group_ids),
              "previousIndividualBuilds": [b["attributes"]["version"] for b in direct]}
    try:
        apple.request("DELETE", "apps/" + app + "/relationships/betaTesters",
                      {"data": [{"type": "betaTesters", "id": old}]})
        report["appSpecificResetAccepted"] = True
    except RuntimeError as e:
        report["appSpecificResetAccepted"] = False
        report["resetError"] = errors(e)
        write(report)
        return
    # Always restore the same owner's app-specific membership; never remove any anonymous tester,
    # expire any builds, delete an Apple user or change role, accounts, other apps or public groups.
    try:
        apple.request("POST", relation(owner_group), {"data": [{"type": "betaTesters", "id": old}]})
        report["existingTesterRelinkAccepted"] = True
    except RuntimeError as e:
        report["existingTesterRelinkAccepted"] = False
        report["relinkError"] = errors(e)
    people = matching(owner_group)
    if not people:
        try:
            apple.request("POST", "betaTesters", {"data": {"type": "betaTesters",
                "attributes": {"firstName": holders[0]["attributes"].get("firstName"), "lastName": holders[0]["attributes"].get("lastName"),
                               "email": addr},
                "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": owner_group}]}}}})
            report["ownerRecreated"] = True
        except RuntimeError as e:
            report["ownerRecreated"] = False
            report["recreateError"] = errors(e)
        for _ in range(3):
            people = matching(owner_group)
            if people:
                break
            time.sleep(2)
    if len(people) != 1:
        report["ownerMembershipRestored"] = False
        write(report)
        raise SystemExit("Unable to verify owner membership restored; investigate immediately.")
    tester = people[0]["id"]
    report["ownerMembershipRestored"] = True
    report["ownerStateAfterReinvite"] = people[0]["attributes"].get("state")
    # Resend the invitation only after the owner is present again.
    try:
        reply = apple.request("POST", "betaTesterInvitations", {"data": {"type": "betaTesterInvitations",
            "relationships": {"app": {"data": {"type": "apps", "id": app}},
                              "betaTester": {"data": {"type": "betaTesters", "id": tester}}}}})
        report["freshInvitationAccepted"] = bool(reply and reply.get("data", {}).get("type") == "betaTesterInvitations")
    except RuntimeError as e:
        report["freshInvitationAccepted"] = False
        report["invitationError"] = errors(e)
    for gid in group_ids:
        if not any(t["id"] == tester for t in members(gid)):
            try:
                apple.request("POST", relation(gid), {"data": [{"type": "betaTesters", "id": tester}]})
            except RuntimeError as e:
                report.setdefault("restoreGroupErrors", []).extend(errors(e))
    b_ids = {b["id"] for b in pages(apple, "betaTesters/" + tester + "/builds?limit=200")}
    for b in direct:
        bid = b["id"]
        if bid not in b_ids:
            try:
                apple.request("POST", "builds/" + bid + "/relationships/individualTesters",
                    {"data": [{"type": "betaTesters", "id": tester}]})
            except RuntimeError as e:
                report.setdefault("restoreBuildErrors", []).extend(errors(e))
    report["internalGroupsRestored"] = all(any(t["id"] == tester for t in members(g)) for g in group_ids)
    after = pages(apple, "betaTesters/" + tester + "/builds?limit=200")
    report["targetDirectAssignmentVerified"] = any(b["id"] == target for b in after)
    report["communityMembersPreserved"] = before_community.issubset({t["id"] for t in members(community)})
    report["ownerStateFinal"] = matching(owner_group)[0]["attributes"].get("state")
    report["targetGroupAssignmentPreserved"] = any(b["id"] == target for b in pages(apple, "betaGroups/" + owner_group + "/builds?limit=200"))
    report["deviceVisibilityVerified"] = False
    write(report)
    assert report["internalGroupsRestored"] and report["targetGroupAssignmentPreserved"] and report["communityMembersPreserved"]

if __name__ == "__main__":
    try:
        main()
    except RuntimeError as e:
        write({"failure": errors(e)})
        raise SystemExit("Apple API operation failed; see redacted report.")
