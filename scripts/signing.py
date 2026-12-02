#!/usr/bin/env python3
"""Persistent project signing identity. Private material stays outside the checkout."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import plistlib
import secrets
import shlex
import ssl
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
POLICY = ROOT / "Resources/signing-policy.json"
PUBLIC_CERT = ROOT / "Resources/SigningCertificate.pem"
BUNDLE_ID = "com.hazyzh.CursorHighlight"


def run(*args):
    result = subprocess.run([str(arg) for arg in args], capture_output=True, text=True)
    if result.returncode:
        # Never echo argv: security/openssl arguments may contain passwords.
        raise RuntimeError(f"{Path(args[0]).name} failed: {result.stderr.strip()}")
    return result.stdout + result.stderr


def signing_dir():
    if os.environ.get("SIGNING_DIR"):
        return Path(os.environ["SIGNING_DIR"]).expanduser().resolve()
    if os.environ.get("CI") == "true":
        return Path(os.environ["RUNNER_TEMP"]) / "cursor-highlight-signing"
    return Path.home() / "Library/Application Support/CursorHighlight/Signing"


def fingerprints(certificate):
    der = ssl.PEM_cert_to_DER_cert(Path(certificate).read_text())
    return {"certificateSHA1": hashlib.sha1(der).hexdigest().upper(),
            "certificateSHA256": hashlib.sha256(der).hexdigest().upper()}


def policy():
    if not POLICY.exists() or not PUBLIC_CERT.exists():
        raise RuntimeError("Stable signing is not configured. Run: python3 scripts/signing.py setup")
    value = json.loads(POLICY.read_text())
    if value.get("bundleIdentifier") != BUNDLE_ID or fingerprints(PUBLIC_CERT) != {
        key: value.get(key) for key in ("certificateSHA1", "certificateSHA256")
    }:
        raise RuntimeError("The public signing certificate does not match the pinned signing policy.")
    return value


def requirement(value):
    return f'identifier "{value["bundleIdentifier"]}" and certificate leaf = H"{value["certificateSHA1"]}"'


def ready():
    value = policy()
    directory = signing_dir()
    for name in ("identity.p12", "identity.password", "signing.keychain-db"):
        if not (directory / name).is_file():
            raise RuntimeError("Signing identity missing. Restore the existing identity; do not generate a replacement certificate.")
    password = (directory / "identity.password").read_text().strip()
    run("/usr/bin/security", "unlock-keychain", "-p", password, directory / "signing.keychain-db")
    return value, directory


def install_identity(directory):
    value = policy()
    password_file = directory / "identity.password"
    password = password_file.read_text().strip()
    keychain = directory / "signing.keychain-db"
    # Check the imported certificate before importing a private key or changing trust settings.
    with tempfile.TemporaryDirectory(prefix="cursor-highlight-cert-") as temp:
        extracted = Path(temp) / "certificate.pem"
        run("/usr/bin/openssl", "pkcs12", "-in", directory / "identity.p12", "-passin", f"file:{password_file}",
            "-clcerts", "-nokeys", "-out", extracted)
        cert_text = extracted.read_text()
        extracted.write_text(cert_text[cert_text.index("-----BEGIN CERTIFICATE-----"):])
        if fingerprints(extracted)["certificateSHA256"] != value["certificateSHA256"]:
            raise RuntimeError("Imported identity differs from the pinned certificate; refusing to change signing identity.")
    if not keychain.exists():
        existing = shlex.split(run("/usr/bin/security", "list-keychains", "-d", "user"))
        try:
            run("/usr/bin/security", "create-keychain", "-p", password, keychain)
        finally:
            run("/usr/bin/security", "list-keychains", "-d", "user", "-s", *existing)
    run("/usr/bin/security", "set-keychain-settings", "-lut", "21600", keychain)
    run("/usr/bin/security", "unlock-keychain", "-p", password, keychain)
    identities = run("/usr/bin/security", "find-identity", "-p", "codesigning", keychain)
    if value["certificateSHA1"] not in identities:
        run("/usr/bin/security", "import", directory / "identity.p12", "-k", keychain, "-P", password,
            "-T", "/usr/bin/codesign", "-T", "/usr/bin/security")
    # Dedicated keychain: this cannot alter ACLs of unrelated keys in the login keychain.
    run("/usr/bin/security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s", "-k", password, keychain)
    trust = ["/usr/bin/security", "add-trusted-cert", "-r", "trustRoot", "-p", "codeSign", "-k", keychain, PUBLIC_CERT]
    if os.environ.get("CI") == "true":
        # GitHub-hosted macOS runner only. Trust expires with the ephemeral runner.
        if os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
            raise RuntimeError("CI certificate trust setup is limited to GitHub-hosted disposable runners.")
        trust = ["/usr/bin/sudo", "-n", *trust[:2], "-d", *trust[2:]]
    run(*trust)
    print("Stable signing identity ready:", value["certificateSHA256"])


def setup():
    directory = signing_dir()
    directory.mkdir(parents=True, exist_ok=True, mode=0o700)
    directory.chmod(0o700)
    if not (directory / "identity.p12").exists():
        if POLICY.exists() or PUBLIC_CERT.exists():
            raise RuntimeError("A certificate is already pinned. Restore its encrypted identity rather than generating a new one.")
        with tempfile.TemporaryDirectory(prefix="cursor-highlight-key-") as temp:
            temp = Path(temp)
            config = temp / "certificate.cnf"
            config.write_text("""[req]
distinguished_name=dn
x509_extensions=extensions
prompt=no
[dn]
CN=Cursor Highlight Stable Signing
O=Cursor Highlight
[extensions]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
subjectKeyIdentifier=hash
""")
            run("/usr/bin/openssl", "req", "-new", "-newkey", "rsa:3072", "-nodes", "-x509", "-sha256", "-days", "3650",
                "-config", config, "-keyout", temp / "key.pem", "-out", temp / "certificate.pem")
            password_file = directory / "identity.password"
            password_file.write_text(secrets.token_urlsafe(48) + "\n")
            password_file.chmod(0o600)
            run("/usr/bin/openssl", "pkcs12", "-export", "-inkey", temp / "key.pem", "-in", temp / "certificate.pem",
                "-name", "Cursor Highlight Stable Signing", "-keypbe", "PBE-SHA1-3DES", "-certpbe", "PBE-SHA1-3DES",
                "-passout", f"file:{password_file}", "-out", directory / "identity.p12")
            (directory / "identity.p12").chmod(0o600)
            PUBLIC_CERT.write_text((temp / "certificate.pem").read_text())
            PUBLIC_CERT.chmod(0o644)
            value = dict(schemaVersion=1, bundleIdentifier=BUNDLE_ID, mode="self-signed", **fingerprints(PUBLIC_CERT))
            POLICY.write_text(json.dumps(value, indent=2) + "\n")
            POLICY.chmod(0o644)
    install_identity(directory)


def import_ci():
    policy()
    directory = signing_dir()
    directory.mkdir(parents=True, exist_ok=True, mode=0o700)
    for key in ("MACOS_SIGNING_P12_BASE64", "MACOS_SIGNING_P12_PASSWORD"):
        if not os.environ.get(key):
            raise RuntimeError(f"Missing {key}; refusing ad-hoc fallback for a release.")
    data = base64.b64decode(os.environ["MACOS_SIGNING_P12_BASE64"], validate=True)
    (directory / "identity.p12").write_bytes(data)
    (directory / "identity.password").write_text(os.environ["MACOS_SIGNING_P12_PASSWORD"] + "\n")
    for name in ("identity.p12", "identity.password"):
        (directory / name).chmod(0o600)
    install_identity(directory)


def verify(app):
    value = policy()
    run("/usr/bin/codesign", "--verify", "--strict", "--all-architectures", "-R", "=" + requirement(value), app)
    if "Signature=adhoc" in run("/usr/bin/codesign", "-dv", app):
        raise RuntimeError("A release must not use ad-hoc signing.")
    embedded = run("/usr/bin/codesign", "-d", "-r-", app).lower()
    if "cdhash" in embedded or value["certificateSHA1"].lower() not in embedded:
        raise RuntimeError("The embedded identity must pin the persistent certificate, not a build-specific hash.")
    print("Verified stable certificate identity:", value["certificateSHA256"])


def sign(app):
    value, directory = ready()
    keychain = directory / "signing.keychain-db"
    # codesign's certificate lookup honors --keychain; its private-key lookup also needs the search list.
    existing = shlex.split(run("/usr/bin/security", "list-keychains", "-d", "user"))
    added = str(keychain) not in existing
    try:
        if added:
            run("/usr/bin/security", "list-keychains", "-d", "user", "-s", *existing, keychain)
        run("/usr/bin/codesign", "--force", "--timestamp=none", "--keychain", keychain,
            "--sign", value["certificateSHA1"], "--requirements", "=designated => " + requirement(value), app)
    finally:
        if added:
            run("/usr/bin/security", "list-keychains", "-d", "user", "-s", *existing)
    verify(app)


def configure_github(repository):
    if repository != "Hazyzh/cursor-highlight":
        raise RuntimeError("Pass the release repository explicitly: Hazyzh/cursor-highlight")
    _, directory = ready()
    values = {"MACOS_SIGNING_P12_BASE64": base64.b64encode((directory / "identity.p12").read_bytes()).decode(),
              "MACOS_SIGNING_P12_PASSWORD": (directory / "identity.password").read_text().strip()}
    for name, value in values.items():
        # Secrets are passed over stdin, never placed in command arguments or logs.
        result = subprocess.run(["gh", "secret", "set", name, "--repo", repository], input=value, text=True, capture_output=True)
        if result.returncode:
            raise RuntimeError(f"Could not configure {name}: {result.stderr.strip()}")
        print("Configured repository secret:", name)


def test_continuity():
    value, _ = ready()
    with tempfile.TemporaryDirectory(prefix="cursor-highlight-continuity-") as temp:
        apps = []
        hashes = []
        embedded_requirements = []
        for version in (1, 2):
            app = Path(temp) / f"version-{version}.app"
            binary = app / "Contents/MacOS/ContinuityTest"
            binary.parent.mkdir(parents=True)
            (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": BUNDLE_ID, "CFBundleExecutable": "ContinuityTest",
                "CFBundleVersion": str(version), "CFBundlePackageType": "APPL"}))
            source = Path(temp) / f"version-{version}.c"
            source.write_text(f"int main(void) {{ return {version}; }}\n")
            run("/usr/bin/clang", source, "-o", binary, "-mmacosx-version-min=13.0")
            hashes.append(hashlib.sha256(binary.read_bytes()).hexdigest())
            sign(app)
            embedded_requirements.append(next(line for line in run("/usr/bin/codesign", "-d", "-r-", app).splitlines() if "designated =>" in line))
            apps.append(app)
        if hashes[0] == hashes[1] or embedded_requirements[0] != embedded_requirements[1]:
            raise RuntimeError("Different code must retain exactly the same designated signing identity.")
        # Check both updates against the identity requirement recorded by the other version.
        for app, other in ((apps[0], embedded_requirements[1]), (apps[1], embedded_requirements[0])):
            run("/usr/bin/codesign", "--verify", "--strict", "-R", "=" + other.split("designated =>", 1)[1].strip(), app)
        print("Signing continuity passed: different binaries, identical certificate-pinned requirements, mutual verification.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["setup", "import-ci", "ready", "sign", "verify", "configure-github", "test-continuity", "clean-ci"])
    parser.add_argument("target", nargs="?")
    args = parser.parse_args()
    os.umask(0o077)
    try:
        if args.command == "setup": setup()
        elif args.command == "import-ci": import_ci()
        elif args.command == "ready": ready()
        elif args.command == "test-continuity": test_continuity()
        elif args.command in ("sign", "verify", "configure-github"):
            if not args.target: parser.error("target is required")
            {"sign": sign, "verify": verify, "configure-github": configure_github}[args.command](args.target)
        elif args.command == "clean-ci":
            if os.environ.get("CI") != "true": raise RuntimeError("Cleanup is restricted to CI.")
            directory = signing_dir()
            if (directory / "signing.keychain-db").exists():
                run("/usr/bin/security", "delete-keychain", directory / "signing.keychain-db")
            for name in ("identity.p12", "identity.password"):
                (directory / name).unlink(missing_ok=True)
    except (RuntimeError, ValueError, OSError) as error:
        print(f"Signing error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
