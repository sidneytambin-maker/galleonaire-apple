"""Prepare the validated release as an isolated owner-only update alongside the production app. No source rebuild, original bundle modification, or public upload."""
import argparse, base64, fnmatch, hashlib, io, json, os, plistlib, subprocess, tempfile, urllib.parse, zipfile
from pathlib import Path
from cryptography.hazmat.primitives import serialization, hashes
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.hazmat.primitives.asymmetric import padding
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from apple_accounts import Apple, TEAM, BUNDLES
from beta_metadata import ROOT, native_gate
from beta_release import query
from diagnose_testflight_access import pages
from local_sign import decode_profile, make_ipa
from macho_seals import slices, signature_blobs, verify
from inspect_local_ipa import native_sections, cms_signature

TARGETS={"Phone":("Sidney’s iPhone","iPhone 16 Pro Max","IPHONE","08de05a953d041a9"),
         "Watch":("Apple Watch Ultra 2","Apple Watch Ultra 2","APPLE_WATCH","e62adbd73a4ce907")}
PUBLIC_KEY = b"""-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAwtDJp6TclceKctZzSCOP
0pYhibhInyfWlU5v8CdDGHpUuYuoXzrxpdlG/kPS8Xz7+gp5gyT6zszGdu7Vc8HB
QLjQuT/bqLRt5DSr5YnE1XuoD8PmIHAyCnh9ysQ5nVwgGcrchjjXuSXDPPh7Y3V2
LorHkxnfNatIYlBozjbTOv7plT8ODstBegtTRRoZSxP6QoUpxnq5xB9W5STXEYRO
j/CJSClKm1x6a+UDhk/ACGkVkXyXwXPum+fbLZvQsJNz+D5vzCTbHDXxVFIiq3Rs
JdCtVeVohZ9omodFTdclu1scyzrQLDXdXKmYk2IvxWSJfeddt9dGjvPvjj7YOWlo
m5tvYTN82ImPl8ikKLoGVnOXjkeJlZyYm6sl1v8jIxPDOyEcyVk1t5MUMi4niePB
yKF4wHHd4eHOaieXc3cKrkSc9P4Yrd+97Q20IdgZhTzQNfF594UXH2CVxolAsKqV
dtce0CfLuylnVi2ZJqxOOtBsgXnmpjWsPdgIwCPFVlu7AgMBAAE=
-----END PUBLIC KEY-----
"""

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--verified-run", required=True)
    args = parser.parse_args()
    run = native_gate(args.verified_run)
    build = str(run["run_number"])
    assert int(build) > 68, "Owner update must be newer than the installed build"
    metadata = json.loads((ROOT / "Docs/TestFlight-Metadata.json").read_text(encoding="utf-8"))
    version = metadata["version"]
    artifacts = json.loads(subprocess.check_output(["gh", "api", f"repos/sidneytambin-maker/galleonaire-apple/actions/runs/{args.verified_run}/artifacts?per_page=100"]))["artifacts"]
    matches = [a for a in artifacts if a["name"] == f"galleonaire-testflight-package-{build}" and not a["expired"]]
    assert len(matches) == 1, "Validated release package is missing or expired"
    artifact_id = matches[0]["id"]
    apple=Apple(base64.b64decode(os.environ["APP_STORE_CONNECT_KEY_BASE64"],validate=True),
                os.environ["APP_STORE_CONNECT_KEY_ID"],os.environ["APP_STORE_CONNECT_ISSUER_ID"])
    cert_data=base64.b64decode(os.environ["APPLE_DISTRIBUTION_P12_BASE64"],validate=True)
    password=os.environ["APPLE_DISTRIBUTION_PASSWORD"].encode()
    private, cert, chain=pkcs12.load_key_and_certificates(cert_data,password)
    assert private is not None and cert is not None
    der=cert.public_bytes(serialization.Encoding.DER)
    certs=[c for c in pages(apple,"certificates?filter[certificateType]=DISTRIBUTION&limit=200")
           if base64.b64decode(c["attributes"]["certificateContent"])==der]
    assert len(certs)==1
    devices=pages(apple,"devices?limit=200")
    selected={}
    for label,(name,model,klass,udid_hash) in TARGETS.items():
        matches=[d for d in devices if d["attributes"].get("name")==name and
                 d["attributes"].get("model")==model and d["attributes"].get("deviceClass")==klass and
                 d["attributes"].get("status")=="ENABLED" and
                 hashlib.sha256(d["attributes"]["udid"].lower().encode()).hexdigest()[:16]==udid_hash]
        assert len(matches)==1, "Exact registered owner device unavailable"
        selected[label]=matches[0]
    raw=subprocess.check_output(["gh","api",f"repos/sidneytambin-maker/galleonaire-apple/actions/artifacts/{artifact_id}/zip"])
    with zipfile.ZipFile(io.BytesIO(raw)) as outer:
        ipas=[n for n in outer.namelist() if n.endswith(".ipa")]
        assert len(ipas)==1
        original=outer.read(ipas[0])
    expected=(ROOT/"Apple/Sources/GalleonaireCore/Resources/library-bank.json").read_bytes()
    count = len(json.loads(expected)["questions"])
    reconciliation = json.loads((ROOT / "Reference/premium-reconciliation.json").read_text(encoding="utf-8"))
    assert count == reconciliation["final"]
    expected_supplement = (ROOT/"Apple/Sources/GalleonaireCore/Resources/exam-additions.json").read_bytes()
    out=ROOT/"Artifacts/OwnerSideBySide"
    out.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work=Path(tmp)
        pk=work/"distribution.p12"; pw=work/"password.txt"; cp=work/"distribution.pem"
        pk.write_bytes(cert_data); pw.write_bytes(password); cp.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
        pk.chmod(0o600); pw.chmod(0o600)
        source=zipfile.ZipFile(io.BytesIO(original))
        paths=source.namelist()
        assert all(".." not in Path(p).parts and not p.startswith("/") for p in paths)
        root="Payload/Galleonaire.app/"
        for n in paths:
            if n.startswith(root) and not n.endswith("/"):
                dest=work/n; dest.parent.mkdir(parents=True,exist_ok=True); dest.write_bytes(source.read(n))
        app=work/"Payload/Galleonaire.app"
        info_paths=list(app.rglob("Info.plist"))
        app_bundles=[p.parent for p in info_paths if p.parent.suffix==".app"]
        assert len(app_bundles)==2
        entitlements_by_label={}
        verification=[]
        for label,bundle in BUNDLES.items():
            bundle_path=next(p for p in app_bundles if plistlib.loads((p/"Info.plist").read_bytes()).get("CFBundleIdentifier")==bundle)
            info=plistlib.loads((bundle_path/"Info.plist").read_bytes())
            assert info["CFBundleVersion"]==build and info["CFBundleShortVersionString"]==version
            executable=bundle_path/info["CFBundleExecutable"]
            executable.chmod(0o755)
            source_ent=plistlib.loads(signature_blobs(next(slices(executable.read_bytes())))[5][8:])
            source_ent.pop("beta-reports-active",None)
            assert source_ent["application-identifier"]==TEAM+"."+bundle
            assert source_ent["com.apple.developer.team-identifier"]==TEAM and source_ent.get("get-task-allow",False)==False
            assert set(source_ent)=={"application-identifier","com.apple.developer.team-identifier","get-task-allow"}, "Unexpected original entitlements"
            source_ent["get-task-allow"]=False
            test_bundle="com.sidneytambin.galleonaire.ownertest" + (".watchkitapp" if label=="Watch" else "")
            source_ent["application-identifier"]=TEAM+"."+test_bundle
            info["CFBundleIdentifier"]=test_bundle
            info["CFBundleDisplayName"]="Galleonaire Owner Test"
            if label=="Watch":
                assert info["WKCompanionAppBundleIdentifier"]==BUNDLES["Phone"]
                info["WKCompanionAppBundleIdentifier"]="com.sidneytambin.galleonaire.ownertest"
            (bundle_path/"Info.plist").write_bytes(plistlib.dumps(info,fmt=plistlib.FMT_BINARY))
            ids=[x for x in pages(apple,"bundleIds?filter[identifier]="+urllib.parse.quote(test_bundle)+"&limit=200") if x["attributes"]["identifier"]==test_bundle]
            assert len(ids)<=1
            if not ids:
                ids=[apple.request("POST","bundleIds",{"data":{"type":"bundleIds","attributes":{"name":"Galleonaire "+label+" Owner Test","identifier":test_bundle,"platform":"IOS"}}})["data"]]
            assert ids[0]["attributes"]["identifier"]==test_bundle
            name="Galleonaire "+label+" Owner Side by Side Ad Hoc"
            existing=[p for p in pages(apple,query("profiles",name=name,profileState="ACTIVE")) if p["attributes"].get("name")==name and p["attributes"].get("profileState")=="ACTIVE"]
            assert len(existing)<=1
            if existing:
                profile=existing[0]
            else:
                profile=apple.request("POST","profiles",{"data":{"type":"profiles","attributes":{"name":name,"profileType":"IOS_APP_ADHOC"},"relationships":{
                    "bundleId":{"data":{"type":"bundleIds","id":ids[0]["id"]}},
                    "certificates":{"data":[{"type":"certificates","id":certs[0]["id"]}]},
                    "devices":{"data":[{"type":"devices","id":selected[label]["id"]}]}}}})["data"]
            assert profile["attributes"]["profileType"]=="IOS_APP_ADHOC" and profile["attributes"]["profileState"]=="ACTIVE"
            profile_raw=base64.b64decode(profile["attributes"]["profileContent"])
            decoded=decode_profile(profile_raw,"openssl")
            assert decoded["TeamIdentifier"]==[TEAM] and der in decoded["DeveloperCertificates"]
            assert {x.lower() for x in decoded["ProvisionedDevices"]}=={selected[label]["attributes"]["udid"].lower()}
            assert not decoded.get("ProvisionsAllDevices")
            permitted=decoded["Entitlements"]
            assert permitted["application-identifier"]==TEAM+"."+test_bundle and permitted["get-task-allow"] is False
            for k,v in source_ent.items():
                allowed=permitted.get(k)
                if isinstance(v,list):
                    assert isinstance(allowed,list) and all(any(fnmatch.fnmatchcase(x,p) for p in allowed) for x in v)
                else:
                    assert allowed==v, "Profile entitlement mismatch"
            (bundle_path/"embedded.mobileprovision").write_bytes(profile_raw)
            ent_file=work/(label+".plist"); ent_file.write_bytes(plistlib.dumps(source_ent))
            entitlements_by_label[label]=(bundle_path,ent_file,source_ent)
        for label in ["Watch","Phone"]:
            target,ent_file,ent=entitlements_by_label[label]
            result=subprocess.run(["rcodesign","sign","--shallow","--p12-file",str(pk),"--p12-password-file",str(pw),
                 "--team-name",TEAM,"--timestamp-url","none","--entitlements-xml-file",str(ent_file),str(target)],
                 capture_output=True)
            assert result.returncode==0,"Owner signing failed (private signer output omitted)"
            info=plistlib.loads((target/"Info.plist").read_bytes())
            exe=target/info["CFBundleExecutable"]
            old=source.read(str(exe.relative_to(work)).replace(os.sep,"/"))
            old_arch=list(slices(old)); new_arch=list(slices(exe.read_bytes()))
            assert len(old_arch)==len(new_arch)
            for b,a in zip(old_arch,new_arch):
                assert native_sections(b)==native_sections(a),"Native executable sections changed"
                blobs=signature_blobs(a)
                assert plistlib.loads(blobs[5][8:])==ent
                cms_signature(blobs,cp,"openssl",work,info["CFBundleIdentifier"])
            verification.append({"platform":label,"nativeSectionsUnchanged":True,"cmsVerified":True,"exactDeviceProfileVerified":True})
        ipa=work/f"Galleonaire-{version}-{build}-OwnerTest.ipa"
        make_ipa(app,ipa)
        r=verify(ipa)
        assert len(r)==2 and not any(x["failures"] for x in r),"Signed resource or code hash verification failed"
        with zipfile.ZipFile(ipa) as z:
            banks=[n for n in z.namelist() if n.endswith("/library-bank.json")]
            assert len(banks)==2 and all(z.read(n)==expected for n in banks)
            supplements=[n for n in z.namelist() if n.endswith("/exam-additions.json")]
            assert len(supplements)==2 and all(z.read(n)==expected_supplement for n in supplements)
            assert z.testzip() is None
            exe_paths={str((target/plistlib.loads((target/"Info.plist").read_bytes())["CFBundleExecutable"]).relative_to(work)).replace(os.sep,"/") for target,_,_ in entitlements_by_label.values()}
            changed_plists={str((target/"Info.plist").relative_to(work)).replace(os.sep,"/") for target,_,_ in entitlements_by_label.values()}
            for name in z.namelist():
                if name in paths and name not in exe_paths and name not in changed_plists and "/_CodeSignature/" not in name and not name.endswith("/embedded.mobileprovision"):
                    assert z.read(name)==source.read(name),"Non-signing resource altered"
        data=ipa.read_bytes()
        key=AESGCM.generate_key(bit_length=256); nonce=os.urandom(12)
        pub=serialization.load_pem_public_key(PUBLIC_KEY)
        wrapped=pub.encrypt(key,padding.OAEP(mgf=padding.MGF1(algorithm=hashes.SHA256()),algorithm=hashes.SHA256(),label=None))
        encrypted=b"GAL1"+wrapped+nonce+AESGCM(key).encrypt(nonce,data,b"GAL1")
        (out/f"Galleonaire-{build}-owner-test.encrypted").write_bytes(encrypted)
        report={"version":version,"build":build,"releaseRunId":args.verified_run,"releaseCommit":run["head_sha"],"releaseArtifactId":artifact_id,"onlyRegisteredOwnerPhoneAndWatch":True,"verified":verification,
                "questionCount":count,"sourceCodeUnchanged":True,"separateBundleIdentifier":"com.sidneytambin.galleonaire.ownertest","displayName":"Galleonaire Owner Test","ipaSHA256":hashlib.sha256(data).hexdigest(),
                "ipaSize":len(data),"outputEncrypted":True,"testflightUpload":False}
        (out/"verification.json").write_text(json.dumps(report,indent=2)+"\n")
        print(json.dumps(report),flush=True)
if __name__=="__main__":
    try:
        main()
    except RuntimeError as e:
        try:
            print("Apple API rejected operation:",json.dumps([{"status":x.get("status"),"code":x.get("code")} for x in json.loads(str(e))]))
        except (TypeError,ValueError):
            print("Apple API operation failed; private details omitted.")
        raise SystemExit(1)
