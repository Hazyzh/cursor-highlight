---
type: runbook
title: Develop and distribute Cursor Highlight
description: Build, test, sign and validate the native macOS application.
owner: Harry Hou
status: proposed
---

# Contributing

## Develop

Use Xcode 16 or newer (Swift 6) with its matching macOS SDK, or a compatible Command Line Tools installation for application builds. Open `Package.swift` in Xcode, or use SwiftPM from the command line. `swift test` also needs the Swift Testing framework supplied by a complete development toolchain. The Swift package owns the deployment floor and dependencies. No Node.js, browser runtime or third-party Swift dependency is required.

```sh
swift build
swift test
SIGNING_MODE=adhoc bash scripts/build-app.sh --debug
open 'app_output/native/Cursor Highlight.app'
```

Launch the bundled executable with `--settings` to open settings immediately, or `--smoke-test` to run the AppKit integration check and exit. Prefer the app bundle over `swift run` when verifying identity, menu-bar behavior and ServiceManagement.

Keep geometry and session rules in `HighlightCore`; it MUST NOT import AppKit or SwiftUI. Place system input and window behavior in the app target. Add focused tests for changed interaction rules and use the [manual checklist](docs/testing/native-macos.md) for OS behavior. The [runtime inventory](docs/architecture/runtime-modules.md) explains ownership.

## Build for distribution

```sh
bash scripts/build-app.sh --universal
```

This compiles Apple Silicon and Intel slices. A normal build produces the host architecture. The script creates an app under `app_output/native`. By default it requires the pinned persistent signing identity; contributors without that identity can explicitly use `SIGNING_MODE=adhoc` for disposable development builds. See [persistent signing setup and recovery](docs/signing.md). Customer packages reject ad-hoc signatures.

## Tag-triggered GitHub Releases (no paid Apple account)

The native workflow signs tagged releases with the same pinned self-signed certificate and publishes a Universal ZIP plus a SHA-256 file. No paid Apple account or notarization profile is required. The release repository requires `MACOS_SIGNING_P12_BASE64` and `MACOS_SIGNING_P12_PASSWORD` Secrets; configure them from the existing identity with `python3 scripts/signing.py configure-github Hazyzh/cursor-highlight`. Tag builds import these into a disposable keychain and verify identity continuity; missing or mismatched credentials fail closed. Main/PR development artifacts explicitly use ad-hoc signing without private signing credentials. See the [signing runbook](docs/signing.md). Only the publishing job receives `contents: write`; GitHub supplies its built-in token. Main-branch pushes, pull requests and manual runs test/build artifacts without publishing a Release.

Before the first release, commit and push the complete native migration, scripts and `.github/workflows/native-macos.yml` to `main`, including deletion of the legacy `.github/workflows/release_mac.yml`. A tag points at a commit: uncommitted files are not included. Choose a new, increasing stable tag in `vMAJOR.MINOR.PATCH` format; prerelease/build suffixes and leading-zero components are rejected to match the in-app version checker.

```sh
# After committing and pushing the reviewed native code to main:
git tag -a v2.0.0 -m 'Native macOS 2.0.0'
git push origin v2.0.0
```

The workflow tests on Apple Silicon and Intel runners, then builds the Universal app. The tag supplies both bundle version fields **in the built app**, before signing. `Resources/Info.plist` remains the development template; no version-bump commit is generated. A release archive is named `CursorHighlight-2.0.0-macOS-universal.zip`, with a matching `.zip.sha256` file.

Publishing creates a draft, uploads both verified files and only then marks it published/latest. Upload failures leave a draft and do not advertise an incomplete update. Rerunning can resume an existing draft; already-published releases are not overwritten—use a new tag/version instead. Check workflow logs and the downloaded archive before announcing a release. Check for Updates compares the release tag with the installed bundle version and opens Releases for manual downloading/replacement; automatic installation is not implemented.

Local packaging and tooling checks:

```sh
python3 -m unittest discover -s Tests/ReleasePipeline -v
bash scripts/package-release.sh v2.0.0
cd app_output/native
shasum -a 256 -c CursorHighlight-2.0.0-macOS-universal.zip.sha256
```

### Downloaded app behavior

The persistent self-signed certificate verifies app identity continuity but does not establish Developer ID trust or Apple notarization. Migration from the old ad-hoc builds requires a fresh screen-capture grant; macOS may still apply its own confirmation policies. Users must unzip and move the app into Applications. After first attempting to open it, macOS may offer **System Settings → Privacy & Security → Open Anyway** for that specific app. Only approve a release you trust; managed Macs may prohibit this. Follow [Apple's instructions](https://support.apple.com/en-us/102445); do not disable Gatekeeper globally. The Release notes include these limitations.

### Optional future Developer ID distribution

This is independent of the automated self-signed release route. If Developer ID credentials are obtained later, build with `SIGNING_IDENTITY` and use the existing notarization script:

```sh
export SIGNING_MODE=developer-id
export SIGNING_IDENTITY='Developer ID Application: Your Name (TEAMID)'
bash scripts/build-app.sh --universal --version v2.0.0
export NOTARY_PROFILE='your-notarytool-profile'
bash scripts/notarize.sh
```

Keep certificates and credentials out of source control. The automated workflow does not call this path.

## Rollback

The previous Electron implementation is backed up on `codex/init`, commit `9ffb22f`. Use a separate checkout to compare or rebuild it. Do not reset a working tree with user changes. The native application uses a separate bundle identifier and settings key; it does not migrate or overwrite Electron settings. Quit an installed Electron copy before running the native app, since both use Option-X. Its old login item should be disabled separately before enabling the native login item.

## Verification

`swift test`, `bash -n scripts/*.sh`, `bash scripts/build-app.sh`, and the bundled `--smoke-test` command. Finish hardware and distribution checks in [native verification](docs/testing/native-macos.md) before declaring a release ready. The pipeline verifies the pinned self-signed identity; it does not claim Developer ID trust or notarization. A live tag-triggered Actions run is still required to verify GitHub token permissions and hosted-runner execution.
