---
type: runbook
title: Persistent local and release signing
description: Protect and reuse one signing identity across local builds and customer updates without a paid Apple account.
owner: Harry Hou
status: proposed
---

## Identity contract

Maintained local builds and customer releases MUST use the certificate pinned by [signing-policy.json](../Resources/signing-policy.json) and [SigningCertificate.pem](../Resources/SigningCertificate.pem). The designated requirement pins both the app identifier and the signing certificate, rather than a changing binary hash. Never weaken it to an identifier-only rule. `scripts/signing.py` verifies the embedded requirement and certificate before packaging.

This self-signed certificate provides persistent code identity, not Developer ID trust or notarization. Customers must still follow macOS's normal per-app opening and privacy authorization flows; they do not need to install the certificate as a system root. Moving from an old ad-hoc build to this identity needs a fresh Screen Recording grant. Matching identity avoids the build-hash mismatch; it cannot guarantee that macOS will never ask for privacy confirmation again. Verify actual upgrade authorization on supported OS versions.

## Local identity and recovery

The maintainer's encrypted P12, password file and dedicated keychain live in `~/Library/Application Support/CursorHighlight/Signing`. The directory is private to the user, and P12/password files use mode 600. Securely back up `identity.p12` and `identity.password` outside the checkout; both are needed for recovery. The unencrypted temporary key is removed after creation. Do not commit private material or print it into logs/chat. The checked-in certificate contains only the public key.

`python3 scripts/signing.py setup` creates a certificate only when no policy has been pinned. After that, it refuses to regenerate the identity. On a replacement Mac, restore the P12 and password file into that directory (mode 700), set both files to mode 600, then run `setup` to restore the dedicated keychain. Trust on the build machine is constrained to code signing. Private-key access is restricted to Apple's signing/security tools, without changing unrelated login-keychain ACLs. Builds temporarily append this dedicated keychain to the search list, then restore the list even on failure.

```sh
python3 scripts/signing.py ready
bash scripts/build-app.sh --debug
python3 scripts/signing.py verify 'app_output/native/Cursor Highlight.app'
python3 scripts/signing.py test-continuity
```

The certificate has a finite validity period. Check expiration with `openssl x509 -in Resources/SigningCertificate.pem -noout -dates` before releases. Losing/replacing the identity changes its pinned requirement and can require customer reauthorization; certificate rotation needs a separate migration decision. A later move to Developer ID is also an identity migration, not an invisible replacement.

Contributors without the private identity may explicitly use `SIGNING_MODE=adhoc bash scripts/build-app.sh --debug` for disposable development builds. `package-release.sh` rejects this mode for customer packages.

## GitHub Releases

The release repository is [Hazyzh/cursor-highlight](https://github.com/Hazyzh/cursor-highlight). Configure its encrypted Secrets from the existing local identity:

```sh
python3 scripts/signing.py configure-github Hazyzh/cursor-highlight
```

The command sends `MACOS_SIGNING_P12_BASE64` and `MACOS_SIGNING_P12_PASSWORD` over stdin directly to GitHub Secrets, without printing values. Do not generate a new certificate in CI. Restrict workflow/tag changes to trusted maintainers: code running a tag build has access to the release signing identity.

The [workflow](../.github/workflows/native-macos.yml) imports credentials only on tag builds, checks the imported certificate against the public policy, and runs the two-version continuity check. Its temporary keychain and P12/password files are removed on success or failure. Build-machine trust is limited to code signing on a disposable GitHub-hosted runner. PR/main artifacts do not receive signing secrets and are explicitly ad-hoc development builds, not customer updates.

Missing Secrets, wrong passwords, a different certificate or ad-hoc output MUST fail the tag build; there is no silent fallback. The package is checked on macOS before being handed to the existing draft/upload/publish process. [Release notes](../scripts/publish-release.sh) use English by default, matching the README. They keep the download visible and place installation guidance, the Chinese translation, the signer fingerprint and generated changelog in separate collapsed sections. The installation guidance still discloses the lack of Apple notarization.

## Verification

- `python3 -m unittest discover -s Tests/ReleasePipeline -v`: public-policy integrity, rejection of missing/wrong identity, no regeneration of a pinned certificate, search-list restoration on signing failure, and release fallback guards alongside existing publication tests.
- `python3 scripts/signing.py test-continuity`: compiles two different native binaries, signs both, checks identical designated requirements and cross-verifies each against the other's identity. This is also a tag-build gate.
- `bash -n scripts/*.sh`, `actionlint`, strict code-signature verification and actual app smoke test before local installation.
- Manual acceptance: authorize one stable-signed installed version, install another version signed by the same certificate without resetting TCC, then check screen capture and OS prompts. Test a downloaded archive on a separate machine. Local signature checks cannot replace these observations or prove a GitHub-hosted run.

Keep the previous installed app archived before migrating. To roll back, restore that archive and reauthorize its different identity if macOS requires it. Do not disable Gatekeeper, edit TCC databases, or reset other applications' permissions.

## Citations

- [Apple: designated requirements and persistent code identity](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/)
- [Apple: self-signed identities and their limits](https://developer.apple.com/library/archive/documentation/Security/Conceptual/CodeSigningGuide/AboutCS/AboutCS.html)
- [GitHub: importing signing credentials on macOS runners](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications)
