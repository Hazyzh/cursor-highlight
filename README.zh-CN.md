# Cursor Highlight

[English](README.md) · 简体中文

原生 macOS 鼠标高亮、屏幕标注与截图工具。让屏幕共享、教学和演示中的鼠标更醒目，也能快速截取窗口或区域，添加标注后复制到剪贴板。

**[下载 macOS 通用版](https://github.com/Hazyzh/cursor-highlight/releases/latest)** · Apple 芯片 / Intel · macOS 13+

## 鼠标高亮演示

![聚光圈跟随鼠标、调整大小和渐隐拖尾](readmeStatic/cursor_highlight_demo.gif)

- **聚焦：** 按 **Option-X** 开始高亮，聚光圈跟随鼠标，点击仍可传递给其他应用。
- **调节：** 按住 **Option** 滚动，调整聚光圈大小，突出局部细节或更大区域。
- **跟随：** 可开启鼠标拖尾，帮助观众跟随移动；停下后拖尾自动淡出。
- **结束：** 按 **Escape** 结束会话，应用继续留在菜单栏待用。

## 截图演示

![选择窗口、添加标注并通过缩略卡片确认复制成功](readmeStatic/screenshot_demo.gif)

- **截图：** 按 **Control-Command-A**，悬停并单击选择窗口，或直接拖动自由框选。
- **标注：** 支持箭头、矩形、椭圆、画笔、文字和马赛克，以及撤销与重做。
- **复制：** 点击 Copy、按 Enter 或双击选区，右下角的缩略卡片和成功勾会确认截图已复制，随后即可粘贴到其他应用。
- **美化：** 新用户默认带紧凑白边、圆角和柔和阴影，可在 Settings 中关闭。

两段动图均使用虚构示例内容。截图和模式切换的快捷键均可在 **Settings → Keyboard Shortcuts** 配置。

## 下载

前往 [最新 Release](https://github.com/Hazyzh/cursor-highlight/releases/latest)，下载 **`CursorHighlight-<version>-macOS-universal.zip`**。

**一个 ZIP 安装包同时支持 Apple 芯片（M 系列、arm64）和 Intel（x86_64）Mac**，macOS 会自动选择对应架构，无需区分下载版本。需要 **macOS 13 或更新版本**。解压后，将 **Cursor Highlight.app** 拖入“应用程序”文件夹。

`.zip.sha256` 是可选的下载完整性校验文件，不是安装包；正常安装只需下载 ZIP。后续发布包采用固定的项目自签名证书，未经 Apple Developer ID 签名或 Apple 公证。旧版可能采用临时签名，迁移到固定证书时需重新授予屏幕录制权限；后续复用同一身份，避免每次构建改变签名，但系统仍可能要求隐私确认。首次打开时，macOS 可能要求你在“系统设置 → 隐私与安全性”中允许打开此应用；请仅在信任该版本时操作。详见 [Apple 打开应用说明](https://support.apple.com/zh-cn/102445)。

## 使用

应用启动后显示在菜单栏中，默认不启用开机启动。从菜单开始使用，会恢复上次选择的 Highlight（高亮）或 Annotate（标注）模式，重启应用后也会记住。

全局键盘快捷键可在 **Settings → Keyboard Shortcuts** 点击录入，保存后立即生效并记住。支持恢复默认；重复或占用会提示，原配置会保留。Esc 固定用于取消/结束。以下为默认配置：

| 操作 | 功能 |
| --- | --- |
| Option-X | 恢复上次使用的模式 / 结束当前会话 |
| Option-A | 切换高亮与标注模式，或开始标注 |
| Control-Command-A | 唤起区域截图，完成后复制到剪贴板 |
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

高亮模式下的点击会穿透到其他应用，标注模式则在屏幕覆盖层接收输入。高亮和屏幕标注不需要屏幕录制权限，也不会安装全局键盘事件监听器。快捷键注册冲突会在工具栏或设置中提示，此时仍可使用菜单栏操作。

按 **Control-Command-A**，或从菜单栏选择 **Take Screenshot**，悬停时会以轻微圆角和淡蓝发光边框预选鼠标下的窗口，单击锁定后即可标注；直接拖动仍可自由框选。Select 工具可移动或重新框选，边缘控制点可调整选区。支持箭头、画笔、矩形、椭圆、马赛克和文字，以及颜色、粗细、撤销、重做和删除。椭圆拖拽时按住 Shift 可画正圆；马赛克拖拽覆盖要打码的区域，粗细可调像素块大小。文字输入框从单行开始，随内容增大；Return 提交，Shift-Return 换行；提交后点击 **Copy**、按 Return / Command-C，或双击截图选区，将截图与标注复制到剪贴板并完成截图。Esc 取消，保留原剪贴板。截图结束后恢复原有高亮或标注会话。

复制成功后，截图会缩进当前屏幕右下角的缩略卡片，显示实际标注结果、成功勾和 **Copied to clipboard（已复制到剪贴板）**，停留片刻后自动消失。**Settings → General → Screenshots** 中的 **Play shutter sound** 提供快门声，新用户默认开启，可自行关闭。

在 **Settings → General → Screenshots** 中的 **Rounded white frame** 为导出的截图添加白色留白、圆角和柔和阴影。新用户默认开启；两项开关均保留已有用户保存的选择。开启后图片尺寸会增加，原截图内容保持清晰。

首次截图需要在系统设置中允许屏幕录制权限；应用不会自动保存或上传截图。多显示器可任选一块框选，首版不跨屏拼接。完整范围见[截图功能需求](docs/features/screenshot/spec.md)。

## 本地构建与运行

项目使用 Swift、AppKit、SwiftUI 和 Core Animation。安装 Xcode 或兼容的 Apple Command Line Tools，要求 Swift 6.0 或更新版本：

```sh
SIGNING_MODE=adhoc bash scripts/build-app.sh
open 'app_output/native/Cursor Highlight.app'
```

维护者本地构建与 GitHub 标签发布默认复用固定证书，无需付费 Apple 开发者账号。上面的显式 ad-hoc 命令供没有项目私钥的贡献者临时开发使用，不能作为客户更新包；配置与恢复见[签名说明](docs/signing.md)。更多说明见 [贡献与发布指南](CONTRIBUTING.md)。

## 发布

将代码和工作流提交并推送到 `main` 后，推送稳定版本标签 `vMAJOR.MINOR.PATCH`，会自动在 Apple 芯片和 Intel 平台运行测试、构建 Universal 通用 ZIP、根据标签写入版本号，并将 ZIP 和校验文件上传至 GitHub Releases。普通主分支推送和 Pull Request 仅生成 CI 构建产物。详见 [发布流程与 macOS 首次打开限制](CONTRIBUTING.md#tag-triggered-github-releases-no-paid-apple-account)。

## 验证

```sh
swift test
SIGNING_MODE=adhoc bash scripts/build-app.sh --debug
'app_output/native/Cursor Highlight.app/Contents/MacOS/CursorHighlight' --smoke-test
```

冒烟测试需要已登录的 macOS 图形会话，会创建并关闭实际覆盖窗口，验证输入模式及绘图与会话清理，然后退出。硬件相关的发布检查与验证记录见 [原生测试计划](docs/testing/native-macos.md)。

[架构文档](docs/index.md) · [贡献指南](CONTRIBUTING.md) · [MIT 许可证](LICENSE)

## 捐赠与支持

如果 Cursor Highlight 对你的演示、教学或屏幕共享有帮助，**请先帮忙点一个 [Star ⭐](https://github.com/Hazyzh/cursor-highlight)**。让更多人发现这个项目，也是持续维护和改进的动力。

欢迎分享给有需要的朋友、反馈问题或贡献代码。感谢你的每一份支持！
