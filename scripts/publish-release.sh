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
REPOSITORY="${GH_REPO:-Hazyzh/cursor-highlight}"
DOWNLOAD_URL="https://github.com/$REPOSITORY/releases/download/$TAG"
cat > "$NOTES" <<EOF
**[下载 macOS 通用版 / Download for macOS]($DOWNLOAD_URL/$ASSET)**

macOS 13+ · Apple Silicon / Intel · Universal ZIP

<details>
<summary>中文：安装与权限说明</summary>

1. 解压 ZIP，将 **Cursor Highlight.app** 拖入“应用程序”文件夹。一个安装包同时支持 Apple 芯片和 Intel Mac。
2. 使用固定的项目自签名证书，**未经 Apple Developer ID 签名或 Apple 公证**。首次打开可能需要在“系统设置 → 隐私与安全性 → 仍要打开”中允许。仅在信任该版本时操作；受管理的 Mac 可能不允许手动放行。[打开说明](https://support.apple.com/zh-cn/102445)
3. 更新复用同一证书和应用身份；从旧临时签名版迁移时，屏幕录制权限需重新授权。macOS 仍可能根据自身策略要求再次确认。
4. 应用内 **Check for Updates** 会打开发布页，下载和替换需手动完成。\`.sha256\` 仅用于可选的完整性校验，安装无需下载。

</details>

<details>
<summary>English: installation and permissions</summary>

1. Unzip and move **Cursor Highlight.app** into Applications. Requires **macOS 13+**; one ZIP supports Apple Silicon and Intel.
2. Signed with a persistent project self-signed certificate; **not Developer ID signed or notarized by Apple**. On first opening, macOS may require **System Settings → Privacy & Security → Open Anyway**. Only approve releases you trust; managed Macs may prohibit overrides. [Opening instructions](https://support.apple.com/en-us/102445)
3. Updates keep the same signing identity. Migrating from an older ad-hoc build requires a fresh Screen Recording grant; macOS may still request privacy confirmation.
4. **Check for Updates** opens the release page; download and replacement remain manual. The \`.sha256\` file is optional and is not an installer.

</details>

<details>
<summary>签名与校验 / Signature and checksums</summary>

固定证书 SHA-256 / Persistent certificate SHA-256:

\`$SIGNING_FINGERPRINT\`

[ZIP SHA-256 校验文件 / Download checksum]($DOWNLOAD_URL/$ASSET.sha256)

</details>
EOF

if DRAFT="$(gh release view "$TAG" --json isDraft --jq .isDraft 2>/dev/null)"; then
  [[ "$DRAFT" == true ]] || { echo "Release $TAG is already published; refusing to replace its assets. Use a new version tag." >&2; exit 1; }
else
  CHANGELOG="$(gh api --method POST "repos/$REPOSITORY/releases/generate-notes" -f "tag_name=$TAG" --jq .body)"
  cat >> "$NOTES" <<EOF

<details>
<summary>完整变更 / Full changelog</summary>

$CHANGELOG

</details>
EOF
  gh release create "$TAG" --verify-tag --draft --title "Cursor Highlight $VERSION" --notes-file "$NOTES"
fi
# An upload failure leaves a draft; /releases/latest cannot advertise incomplete assets.
gh release upload "$TAG" "$ARTIFACT_DIR/$ASSET" "$ARTIFACT_DIR/$ASSET.sha256" --clobber
gh release edit "$TAG" --draft=false --latest
