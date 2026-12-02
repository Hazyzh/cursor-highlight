import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("project_signing", ROOT / "scripts/signing.py")
signing = importlib.util.module_from_spec(spec)
spec.loader.exec_module(signing)


class SigningTests(unittest.TestCase):
    def test_public_certificate_matches_pinned_identity(self):
        value = signing.policy()
        self.assertEqual(value["certificateSHA256"], signing.fingerprints(signing.PUBLIC_CERT)["certificateSHA256"])
        self.assertNotIn("PRIVATE KEY", signing.PUBLIC_CERT.read_text())

    def test_requirement_pins_certificate_instead_of_build_hash(self):
        value = signing.policy()
        required = signing.requirement(value)
        self.assertIn('identifier "com.hazyzh.CursorHighlight"', required)
        self.assertIn(value["certificateSHA1"], required)
        self.assertIn("certificate leaf", required)
        self.assertNotIn("cdhash", required)

    def test_missing_or_modified_policy_fails_closed(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "policy.json"
            with patch.object(signing, "POLICY", path):
                with self.assertRaises(RuntimeError):
                    signing.policy()
                value = json.loads((ROOT / "Resources/signing-policy.json").read_text())
                value["certificateSHA256"] = "0" * 64
                path.write_text(json.dumps(value))
                with self.assertRaises(RuntimeError):
                    signing.policy()

    def test_setup_never_replaces_an_existing_pinned_identity(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(signing, "signing_dir", return_value=Path(temp)), patch.object(signing, "run") as run:
            with self.assertRaisesRegex(RuntimeError, "Restore"):
                signing.setup()
            run.assert_not_called()

    def test_missing_private_material_does_not_fall_back(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(signing, "signing_dir", return_value=Path(temp)), patch.object(signing, "run") as run:
            with self.assertRaisesRegex(RuntimeError, "identity missing"):
                signing.ready()
            run.assert_not_called()

    def test_ci_requires_both_secrets_without_generating_keys(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(signing, "signing_dir", return_value=Path(temp)), patch.dict(os.environ, {}, clear=True), patch.object(signing, "install_identity") as install:
            with self.assertRaisesRegex(RuntimeError, "Missing MACOS_SIGNING_P12_BASE64"):
                signing.import_ci()
            install.assert_not_called()

    def test_wrong_import_certificate_is_rejected_before_keychain_changes(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            (directory / "identity.password").write_text("example-password")
            def extract(*args):
                self.assertEqual(args[0:2], ("/usr/bin/openssl", "pkcs12"))
                Path(args[-1]).write_text(signing.PUBLIC_CERT.read_text())
                return ""
            value = dict(signing.policy(), certificateSHA256="0" * 64)
            with patch.object(signing, "policy", return_value=value), patch.object(signing, "run", side_effect=extract) as run:
                with self.assertRaisesRegex(RuntimeError, "differs"):
                    signing.install_identity(directory)
                self.assertEqual(run.call_count, 1)

    def test_keychain_search_list_is_restored_when_signing_fails(self):
        calls = []
        def command(*args):
            calls.append(args)
            if args[:4] == ("/usr/bin/security", "list-keychains", "-d", "user") and len(args) == 4:
                return '"/existing/login.keychain-db"\n'
            if args[0] == "/usr/bin/codesign":
                raise RuntimeError("sign failed")
            return ""
        with patch.object(signing, "ready", return_value=(signing.policy(), Path("/private/example"))), patch.object(signing, "run", side_effect=command):
            with self.assertRaisesRegex(RuntimeError, "sign failed"):
                signing.sign("example.app")
        self.assertEqual(calls[-1], ("/usr/bin/security", "list-keychains", "-d", "user", "-s", "/existing/login.keychain-db"))

    def test_release_packaging_rejects_missing_identity_even_with_adhoc_env(self):
        with tempfile.TemporaryDirectory() as temp:
            env = dict(os.environ, SIGNING_DIR=temp, SIGNING_MODE="adhoc")
            result = subprocess.run(["bash", str(ROOT / "scripts/package-release.sh"), "v2.1.0"], env=env, capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("identity missing", result.stderr)

    def test_ci_limits_signing_secrets_to_tag_builds(self):
        workflow = (ROOT / ".github/workflows/native-macos.yml").read_text()
        import_step = workflow[workflow.index("- name: Import persistent"):workflow.index("- name: Build and package")]
        self.assertIn("if: startsWith(github.ref, 'refs/tags/')", import_step)
        self.assertIn("MACOS_SIGNING_P12_BASE64", import_step)
        self.assertIn("if: always() && startsWith(github.ref, 'refs/tags/')", workflow)
        self.assertIn("SIGNING_MODE=adhoc bash scripts/build-app.sh --universal", workflow)


if __name__ == "__main__":
    unittest.main()
