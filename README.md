# Cursor Highlight

[简体中文](#简体中文) · [English](#english)

原生 macOS 鼠标高亮与屏幕标注工具，让屏幕共享、教学和演示中的鼠标位置更容易被看到。

A native macOS menu-bar app that helps people follow your cursor during screen sharing, lessons and presentations.

![Original interaction demo](readmeStatic/cursor_highlight_demo.gif)

## 简体中文

### 下载

前往 [最新 Release](https://github.com/Hazyzh/cursor-highlight/releases/latest)，下载 **`CursorHighlight-<version>-macOS-universal.zip`**。

**一个 ZIP 安装包同时支持 Apple 芯片（M 系列、arm64）和 Intel（x86_64）Mac**，macOS 会自动选择对应架构，无需区分下载版本。需要 **macOS 13 或更新版本**。解压后，将 **Cursor Highlight.app** 拖入“应用程序”文件夹。

`.zip.sha256` 是可选的下载完整性校验文件，不是安装包；正常安装只需下载 ZIP。发布包采用 ad-hoc 临时签名，未经 Apple 公证。首次打开时，macOS 可能要求你在“系统设置 → 隐私与安全性”中允许打开此应用；请仅在信任该版本时操作。详见 [Apple 打开应用说明](https://support.apple.com/zh-cn/102445)。

### 使用

应用启动后显示在菜单栏中，默认不启用开机启动。从菜单开始使用，会恢复上次选择的 Highlight（高亮）或 Annotate（标注）模式，重启应用后也会记住。

| 操作 | 功能 |
| --- | --- |
| Option-X | 恢复上次使用的模式 / 结束当前会话 |
| Option-A | 切换高亮与标注模式，或开始标注 |
| Escape | 结束当前会话，保留菜单栏应用运行 |
| 高亮模式下 Option + 滚轮 | 调整聚光区域大小；普通点击和滚动继续传递给其他应用 |
| 标注模式下滚轮 | 调整聚光区域大小 |
| 标注模式下鼠标左键拖动 | 绘制、移动所选图形，或通过控制点调整大小 |
| Backspace / 向前删除键 | 删除所选标注 |
| Command-V / Paste 按钮 | 在标注模式下粘贴图片 |
| Command-Z / Undo 按钮 | 撤销上一步标注操作 |
| Shift-Command-Z / Redo 按钮 | 重做上一步撤销的操作 |

通过悬浮工具栏切换模式、工具、颜色和线宽。粘贴的图片可以作为背景继续标注。设置中可调整聚光半径、背景透明度、聚光动画、鼠标拖尾和开机启动。高亮模式支持渐隐拖尾，保留系统鼠标的外观和点击位置。从标注切回高亮会保留绘图；结束会话、打开设置或退出应用时，会清空当前绘图和粘贴的图片。

绘图工具和颜色按钮的点击区域为 40 点。一次完整的绘制、移动或缩放会作为一步撤销，也支持撤销图片粘贴、删除和清空操作。撤销后产生新编辑会清除重做记录；会话结束时清空撤销历史。

点击工具栏的收起按钮，可以将面板收为右下角的半透明小图标。悬停时图标恢复不透明，点击即可展开；收起状态会被记住，并保留当前模式和标注。也可从菜单栏选择 **Show Controls** 展开面板。

高亮模式下的点击会穿透到其他应用，标注模式则在屏幕覆盖层接收输入。正常使用不会录屏，也不会安装全局键盘事件监听器。快捷键注册冲突会在工具栏或设置中提示，此时仍可使用菜单栏操作。

### 本地构建与运行

项目使用 Swift、AppKit、SwiftUI 和 Core Animation。安装 Xcode 或兼容的 Apple Command Line Tools，要求 Swift 6.0 或更新版本：

```sh
bash scripts/build-app.sh
open 'app_output/native/Cursor Highlight.app'
```

本地构建和 GitHub 自动发布均采用 ad-hoc 临时签名，无需付费 Apple 开发者账号。更多说明见 [贡献与发布指南](CONTRIBUTING.md)。

### 发布

将代码和工作流提交并推送到 `main` 后，推送稳定版本标签 `vMAJOR.MINOR.PATCH`，会自动在 Apple 芯片和 Intel 平台运行测试、构建 Universal 通用 ZIP、根据标签写入版本号，并将 ZIP 和校验文件上传至 GitHub Releases。普通主分支推送和 Pull Request 仅生成 CI 构建产物。详见 [发布流程与 macOS 首次打开限制](CONTRIBUTING.md#tag-triggered-github-releases-no-paid-apple-account)。

### 验证

```sh
swift test
bash scripts/build-app.sh --debug
'app_output/native/Cursor Highlight.app/Contents/MacOS/CursorHighlight' --smoke-test
```

冒烟测试需要已登录的 macOS 图形会话，会创建并关闭实际覆盖窗口，验证输入模式及绘图与会话清理，然后退出。硬件相关的发布检查与验证记录见 [原生测试计划](docs/testing/native-macos.md)。

[架构文档](docs/index.md) · [贡献指南](CONTRIBUTING.md) · [MIT 许可证](LICENSE)

## English

### Download

Open the [latest release](https://github.com/Hazyzh/cursor-highlight/releases/latest) and download **`CursorHighlight-<version>-macOS-universal.zip`**.

**One ZIP supports both Apple Silicon (M-series, arm64) and Intel (x86_64) Macs.** macOS automatically runs the matching architecture; you do not need to choose a chip-specific download. Requires **macOS 13 or later**. Unzip it and move **Cursor Highlight.app** into Applications.

The `.zip.sha256` file is an optional download-integrity checksum, not an installer. You only need the ZIP to install the app. Release builds are ad-hoc signed and not notarized. On first opening, macOS may require per-app approval in **System Settings → Privacy & Security → Open Anyway**; only do this if you trust the release. See [Apple's instructions](https://support.apple.com/en-us/102445).

### Usage

The app starts in the menu bar, without enabling login startup. Start a session from its menu; it resumes your last Highlight or Annotate mode, including after restarting the app.

| Control | Behavior |
| --- | --- |
| Option-X | Resume the last selected mode / end the current session |
| Option-A | Switch between spotlight and annotation, or start annotation |
| Escape | End the session; keep the menu-bar app running |
| Option-scroll in spotlight | Resize spotlight while clicks and ordinary scrolling pass through |
| Scroll in annotation | Resize spotlight |
| Left drag in annotation | Draw, move a selected shape, or resize through its handles |
| Backspace / forward delete | Delete the selected annotation |
| Command-V / Paste button | Paste an image in annotation mode |
| Command-Z / Undo button | Undo the last annotation operation |
| Shift-Command-Z / Redo button | Restore the last undone operation |

Use the floating toolbar to switch modes, tools, colors and widths. Pasted images are background content you can annotate over. Settings controls radius, background opacity, aperture animation, cursor trail and login startup. In Highlight, an optional fading trail helps viewers follow the native cursor; its original appearance and click position are preserved. There is no stationary light or cursor animation. Moving from annotation back to spotlight preserves the drawing. Ending a session, opening Settings, or quitting clears its drawings and pasted images.

Drawing tools and color tiles have full 40-point click targets. Undo groups an entire stroke, move or resize into one operation, and also supports image paste, deletion and Clear. A new edit replaces the redo branch. Undo history belongs to the current session and is cleared when the session ends.

The toolbar's collapse button hides it as a small, semi-transparent icon in the lower-right corner. Hover to make the icon fully visible and click to restore the controls. Collapsing preserves your mode and annotations, and the collapsed preference is remembered. You can also use **Show Controls** in the menu-bar menu to expand it.

Spotlight passes clicks through to other applications. Annotation accepts input across display overlays. Ordinary operation does not record the screen or install a global keyboard event monitor. A conflicting registered shortcut is reported in the toolbar/settings; menu-bar controls remain available.

### Build and open

Built with Swift, AppKit, SwiftUI and Core Animation. Install Xcode or a compatible Apple Command Line Tools toolchain with Swift 6.0 or later:

```sh
bash scripts/build-app.sh
open 'app_output/native/Cursor Highlight.app'
```

Local and automated GitHub release bundles are ad-hoc signed without a paid Apple account. See [contributing and release instructions](CONTRIBUTING.md).

### Releases

After the native code and workflow are committed/pushed to `main`, pushing a new stable `vMAJOR.MINOR.PATCH` tag runs tests on Apple Silicon and Intel, builds a Universal ZIP, stamps its version from the tag and uploads the ZIP/checksum to GitHub Releases. Main pushes and pull requests produce CI artifacts only. See [release instructions and macOS opening limitations](CONTRIBUTING.md#tag-triggered-github-releases-no-paid-apple-account).

### Verification

```sh
swift test
bash scripts/build-app.sh --debug
'app_output/native/Cursor Highlight.app/Contents/MacOS/CursorHighlight' --smoke-test
```

The smoke test needs a logged-in graphical macOS session. It creates and closes actual overlay windows, verifies input modes and drawing/session cleanup, then exits. Hardware-specific release checks and verification evidence live in the [native test plan](docs/testing/native-macos.md).

[Architecture and migration documentation](docs/index.md) · [Contributing](CONTRIBUTING.md) · [MIT license](LICENSE)
