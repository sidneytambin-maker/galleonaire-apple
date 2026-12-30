"""Install the pinned upstream universal binary, avoiding an Intel source build."""
import hashlib
import os
from pathlib import Path
import subprocess
import urllib.request
import zipfile

VERSION = "2.49.1"
SHA256 = "85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b"


def main():
    root = Path(os.environ["RUNNER_TEMP"]) / ("galleonaire-xcodegen-" + VERSION)
    root.mkdir(exist_ok=True)
    archive = root / "xcodegen.zip"
    with urllib.request.urlopen(
        f"https://github.com/yonaskolb/XcodeGen/releases/download/{VERSION}/xcodegen.zip", timeout=90
    ) as response:
        archive.write_bytes(response.read())
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
        raise RuntimeError("XcodeGen upstream checksum mismatch")
    with zipfile.ZipFile(archive) as package:
        package.extractall(root)
    binary = root / "xcodegen/bin/xcodegen"
    binary.chmod(0o755)
    version = subprocess.check_output([str(binary), "--version"], text=True).strip()
    if version != "Version: " + VERSION:
        raise RuntimeError("Unexpected XcodeGen version: " + version)
    with open(os.environ["GITHUB_PATH"], "a") as environment:
        environment.write(str(binary.parent) + "\n")
    print(version + " (verified upstream universal binary)")


if __name__ == "__main__":
    main()
