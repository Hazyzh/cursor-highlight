#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ $# -eq 2 && "$1" == v* ]] || { echo "Usage: $0 v2.0.1 /path/to/artifacts" >&2; exit 2; }
TAG="$1"
VERSION="$(python3 "$ROOT/scripts/release-version.py" "$TAG")"
ARTIFACT_DIR="$(cd "$2" && pwd)"
ASSET="CursorHighlight-${VERSION}-macOS-universal.zip"
SIGNING_FINGERPRINT="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["certificateSHA256"])' "$ROOT/Resources/signing-policy.json")"
[[ -s "$ARTIFACT_DIR/$ASSET" && -s "$ARTIFACT_DIR/$ASSET.sha256" ]]
EXPECTED="$(shasum -a 256 "$ARTIFACT_DIR/$ASSET" | cut -d ' ' -f 1)  $ASSET"
[[ "$(cat "$ARTIFACT_DIR/$ASSET.sha256")" == "$EXPECTED" ]] || { echo "Release checksum mismatch" >&2; exit 1; }

NOTES="$(mktemp)"
trap 'rm -f "$NOTES"' EXIT
cat > "$NOTES" <<EOF
## 中文说明

原生 macOS 鼠标高亮与屏幕标注工具，支持 **macOS 13 或更新版本**。

**只需下载 ${ASSET}，一个 ZIP 安装包同时支持 Apple 芯片（M 系列、arm64）和 Intel（x86_64）Mac。** macOS 会自动选择对应架构，无需区分下载版本。

解压后，将 **Cursor Highlight.app** 拖入“应用程序”文件夹。**$ASSET.sha256** 是可选的下载完整性校验文件，不是安装包，安装应用无需下载它。

此版本使用**固定的项目自签名证书**，不是 ad-hoc 临时签名，**未经 Apple Developer ID 签名或 Apple 公证**。后续版本复用同一证书和应用身份；从旧临时签名版迁移时，屏幕录制权限需要重新授权一次。系统仍可能根据自身策略要求再次确认，不能承诺永久免授权。

证书 SHA-256 指纹：\`$SIGNING_FINGERPRINT\`。首次尝试打开后，macOS 可能要求你在“**系统设置 → 隐私与安全性 → 仍要打开**”中允许此应用。请仅在信任该版本时操作；受组织管理的 Mac 可能不允许手动放行。详见 [Apple 打开应用说明](https://support.apple.com/zh-cn/102445)，无需全局关闭 Gatekeeper，也无需将证书安装为系统根证书。

应用内的 **Check for Updates（检查更新）** 会在发现较新的稳定版本时提示并打开 GitHub Releases；下载和替换应用仍需手动完成。

## English

Native Cursor Highlight for **macOS 13 or later**.

**Download only $ASSET. One ZIP supports both Apple Silicon (M-series, arm64) and Intel (x86_64) Macs.** macOS automatically runs the matching architecture; you do not need to choose a chip-specific download.

Unzip it and move **Cursor Highlight.app** into Applications. The accompanying **$ASSET.sha256** file is an optional download-integrity checksum, not an installer; it is not required to install the app.

This build uses a **persistent project self-signed certificate**, rather than ad-hoc signing. It is **not Developer ID signed or notarized by Apple**. Updates retain the same certificate and designated app identity. Migrating from an older ad-hoc build requires a fresh Screen Recording grant. macOS may still require additional confirmation under its own privacy policies; uninterrupted authorization is not guaranteed.

Certificate SHA-256: \`$SIGNING_FINGERPRINT\`. After attempting to open the app, macOS may require you to approve this specific app in **System Settings → Privacy & Security → Open Anyway**. Only do this if you trust this release; managed Macs may prohibit overrides. See [Apple's instructions](https://support.apple.com/en-us/102445). Do not disable Gatekeeper globally or install the certificate as a system root.

The app's **Check for Updates** opens GitHub Releases when a newer stable release is available; downloading and replacing the app remains manual.
EOF

if DRAFT="$(gh release view "$TAG" --json isDraft --jq .isDraft 2>/dev/null)"; then
  [[ "$DRAFT" == true ]] || { echo "Release $TAG is already published; refusing to replace its assets. Use a new version tag." >&2; exit 1; }
else
  gh release create "$TAG" --verify-tag --draft --title "Cursor Highlight $VERSION" --notes-file "$NOTES" --generate-notes
fi
# An upload failure leaves a draft; /releases/latest cannot advertise incomplete assets.
gh release upload "$TAG" "$ARTIFACT_DIR/$ASSET" "$ARTIFACT_DIR/$ASSET.sha256" --clobber
gh release edit "$TAG" --draft=false --latest
