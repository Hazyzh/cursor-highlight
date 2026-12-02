import hashlib
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("release_version", ROOT / "scripts/release-version.py")
versioning = importlib.util.module_from_spec(spec)
spec.loader.exec_module(versioning)


class VersionTests(unittest.TestCase):
    def test_stable_tag_matches_update_checker_format(self):
        self.assertEqual(versioning.normalize("v2.10.3"), "2.10.3")
        self.assertEqual(versioning.normalize("2.10.3"), "2.10.3")

    def test_rejects_unsupported_or_unsafe_tags(self):
        for value in ["v2", "v2.0", "v02.0.0", "v2.0.1-beta.1", "v2.0.1+build", "v2.0.0\n", "v2.0.0;touch /tmp/unsafe"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                versioning.normalize(value)

    def test_stamps_both_versions_without_changing_other_bundle_fields(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Info.plist"
            original = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())
            path.write_bytes(plistlib.dumps(original))
            versioning.stamp(path, "v2.1.4")
            actual = plistlib.loads(path.read_bytes())
            expected = dict(original, CFBundleShortVersionString="2.1.4", CFBundleVersion="2.1.4")
            self.assertEqual(actual, expected)

    def test_invalid_version_does_not_mutate_plist(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Info.plist"
            path.write_bytes((ROOT / "Resources/Info.plist").read_bytes())
            before = path.read_bytes()
            with self.assertRaises(ValueError):
                versioning.stamp(path, "v2.0.0-rc.1")
            self.assertEqual(path.read_bytes(), before)


class PublishTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.directory = Path(self.temporary.name)
        self.asset = self.directory / "CursorHighlight-2.1.0-macOS-universal.zip"
        self.asset.write_bytes(b"test archive")
        self.checksum = self.directory / (self.asset.name + ".sha256")
        self.checksum.write_text(hashlib.sha256(self.asset.read_bytes()).hexdigest() + "  " + self.asset.name + "\n")
        self.calls = self.directory / "calls.jsonl"
        # Record CLI commands locally. No credentials or network operations are used in these tests.
        stub = self.directory / "gh"
        stub.write_text('''#!/usr/bin/env python3
import json, os, sys
with open(os.environ["GH_TEST_CALLS"], "a") as log:
    log.write(json.dumps(sys.argv[1:]) + "\\n")
command = sys.argv[1:3]
if sys.argv[1] == "api":
    print("## Changes")
if command == ["release", "view"]:
    state = os.environ.get("GH_TEST_STATE", "missing")
    if state == "missing": sys.exit(1)
    print("true" if state == "draft" else "false")
if command == ["release", "upload"] and os.environ.get("GH_TEST_FAIL_UPLOAD"):
    sys.exit(1)
''')
        stub.chmod(0o755)
        self.env = dict(os.environ, PATH=str(self.directory) + os.pathsep + os.environ["PATH"], GH_TEST_CALLS=str(self.calls))

    def run_publish(self):
        return subprocess.run(["bash", str(ROOT / "scripts/publish-release.sh"), "v2.1.0", str(self.directory)],
                              env=self.env, capture_output=True, text=True)

    def commands(self):
        return [json.loads(line) for line in self.calls.read_text().splitlines()] if self.calls.exists() else []

    def test_create_as_draft_upload_then_publish(self):
        result = self.run_publish()
        self.assertEqual(result.returncode, 0, result.stderr)
        commands = [c for c in self.commands() if c[0] == "release"]
        self.assertEqual([c[1] for c in commands], ["view", "create", "upload", "edit"])
        self.assertIn("--draft", commands[1])
        self.assertIn("--verify-tag", commands[1])
        self.assertIn("--draft=false", commands[-1])
        self.assertIn("--latest", commands[-1])

    def test_failed_upload_never_publishes(self):
        self.env["GH_TEST_FAIL_UPLOAD"] = "1"
        self.assertNotEqual(self.run_publish().returncode, 0)
        self.assertNotIn("edit", [c[1] for c in self.commands()])

    def test_resume_existing_draft(self):
        self.env["GH_TEST_STATE"] = "draft"
        self.assertEqual(self.run_publish().returncode, 0)
        self.assertEqual([c[1] for c in self.commands()], ["view", "upload", "edit"])

    def test_never_overwrites_published_release(self):
        self.env["GH_TEST_STATE"] = "published"
        self.assertNotEqual(self.run_publish().returncode, 0)
        self.assertEqual([c[1] for c in self.commands()], ["view"])

    def test_rejects_corrupt_artifact_before_using_github(self):
        self.asset.write_bytes(b"corrupt archive")
        self.assertNotEqual(self.run_publish().returncode, 0)
        self.assertEqual(self.commands(), [])

    def test_missing_asset_never_creates_release(self):
        self.asset.unlink()
        self.assertNotEqual(self.run_publish().returncode, 0)
        self.assertEqual(self.commands(), [])


if __name__ == "__main__":
    unittest.main()
