"""Validate the tag, then optionally verify and stage the signed Android APK."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import zipfile

CERT = "1cddcef688e6fae4378eeed0e387dd735426030f38920b9378f3c0d8ee1ebb0b"


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def verify(tag, apk):
    spec = Path("pubspec.yaml").read_text(encoding="utf-8")
    match = re.search(r"^version: (\d+\.\d+\.\d+)\+([1-9]\d*)$", spec, re.M)
    require(match, "Expected version: X.Y.Z+N in pubspec.yaml")
    version, code = match.groups()
    require(tag == "v" + version, f"Expected tag v{version}")
    print(f"Version {version}, versionCode {code}")
    if apk is None:
        return
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "36.0.0"
    signer = tools / ("apksigner.bat" if os.name == "nt" else "apksigner")
    aapt = tools / ("aapt.exe" if os.name == "nt" else "aapt")

    def run(*args):
        return subprocess.check_output(args, encoding="utf-8", errors="replace")

    certs = run(signer, "verify", "--print-certs", apk)
    fingerprints = re.findall(r"Signer #\d+ certificate SHA-256 digest: (\w+)", certs)
    require(fingerprints == [CERT], "Unexpected signing certificate")
    info = run(aapt, "dump", "badging", apk)
    expected = f"package: name='com.jianzhang.ledger' versionCode='{code}' versionName='{version}'"
    require(info.startswith(expected), "Incorrect app ID or version")
    require("sdkVersion:'26'" in info.splitlines(), "Incorrect minSdk")
    require("application-debuggable" not in info, "Debuggable APK")
    permissions = run(aapt, "dump", "permissions", apk)
    require("android.permission.INTERNET" not in permissions, "Network permission")
    with zipfile.ZipFile(apk) as z:
        libs = {name for name in z.namelist() if name.startswith("lib/")}
        for lang in ("chi_sim", "eng"):
            model = f"assets/tessdata/{lang}.traineddata"
            original = (Path("android/app/src/main") / model).read_bytes()
            require(original and z.read(model) == original, f"Invalid model: {model}")
    prefix = "lib/arm64-v8a/"
    require(all(name.startswith(prefix) for name in libs), "Unexpected ABI")
    require(prefix + "libsqlite3.so" not in libs, "Unexpected plaintext SQLite library")
    for lib in ("libapp.so", "libflutter.so", "libsqlite3mc.so", "libdartjni.so",
                "libtesseract.so", "libleptonica.so"):
        require(prefix + lib in libs, f"Missing {lib}")
    dest = Path("dist") / f"JianZhang-{tag}-arm64-v8a.apk"
    dest.parent.mkdir(exist_ok=True)
    shutil.copyfile(apk, dest)
    digest = hashlib.sha256(dest.read_bytes()).hexdigest()
    dest.with_suffix(".apk.sha256").write_bytes(f"{digest}  {dest.name}\n".encode())
    print(f"Verified {dest} SHA-256 {digest}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("tag")
    parser.add_argument("--apk", type=Path)
    args = parser.parse_args()
    verify(args.tag, args.apk)
