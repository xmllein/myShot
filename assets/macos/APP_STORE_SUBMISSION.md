# myShot — Mac App Store 上架与提审指南

本文档整理了在 **App Store Connect** 提交 `myShot`（macOS）所需的全部信息、双语商店文案、隐私声明、审核备注及打包上传步骤。

---

## 1. 一键构建与上传（推荐：Xcode 自动签名）

无需手动在网页端配置证书或 Provisioning Profile，直接用 Xcode 自动签名并 Archive：

```bash
# 1. 生成（或刷新）Mac App Store 专用 Xcode 工程
python3 scripts/generate-mas-xcodeproj.py

# 2. 用 Xcode 打开工程
open myShotMAS.xcodeproj
```

在 Xcode 中操作：
1. 选中顶部 Target **`myShotMAS`** → **Signing & Capabilities**，确认 Team 为你的开发者团队（`7F93YE92J7`），**Automatically manage signing** 已勾选。
2. 菜单栏选择 **Product → Archive**（目标设备选 **Any Mac (Apple Silicon, Intel)**）。
3. 归档完成后在 Organizer 点击 **Distribute App → App Store Connect → Upload**。

> 如需命令行打包 `.pkg`（配合 Transporter 或 CI），可使用 `scripts/release-mas.sh`（详见脚本顶部注释）。

---

## 2. App Store Connect 基础配置

| 字段 | 填写值 |
| --- | --- |
| 平台 | macOS |
| Bundle ID | `io.myshot.app`（如需与直装版独立并存，可改为 `io.myshot.mas` 并用 `--bundle-id io.myshot.mas` 重新生成工程） |
| 主要类别 | 效率（Productivity） |
| 次要类别 | 工具（Utilities） |
| 隐私政策 URL | `https://xmllein.github.io/myShot/privacy.html` |
| 技术支持 URL | `https://github.com/xmllein/myShot/issues` |
| 营销 URL | `https://xmllein.github.io/myShot/` |
| 加密合规 | 否（`Info.plist` 已设置 `ITSAppUsesNonExemptEncryption = false`） |
| App 隐私（营养标签） | **不收集数据（Data Not Collected）** — Mac App Store 版无网络权限，100% 本地离线运行 |

---

## 3. 商店文案（可直接复制粘贴）

### 简体中文（zh-Hans）

- **名称（≤30 字符）**：`myShot - 截图、标注与录屏`
- **副标题（≤30 字符）**：`原生轻快，离线隐私，一应俱全`
- **宣传文本（≤170 字符）**：
  > 原生 Swift 打造的 macOS 菜单栏截图与录屏工具：精准选区、标注打码、桌面贴图、长截图拼接、离线 OCR 文字识别、设备外壳美化与高清录屏，完全离线不收集任何数据。
- **关键词（≤100 字符）**：
  `截图,录屏,长截图,贴图,标注,马赛克,打码,OCR,文字识别,截屏,屏幕录制,GIF,取色,效率`
- **描述**：
  ```text
  myShot 是一款专为 macOS 原生打造的轻量化截图与录屏工具。常驻菜单栏，随叫随到，无需账号、无广告、无任何数据收集，所有图像处理与文字识别均在你的 Mac 本地完成。

  【精准截图与丰富标注】
  • 智能吸附窗口边缘，支持自由选区、全屏、延时截图与重复上次区域
  • 矩形、椭圆、箭头、画笔、荧光笔、序号步骤、文字注释一站式完成
  • 一键智能打码与马赛克/毛玻璃遮挡，自动保护隐私信息
  • 内置实时取色器与放大镜，像素级精准对齐

  【置顶贴图与离线 OCR】
  • 将任意截图或剪贴板图片置顶悬浮在桌面最前，支持缩放、调透明度与多图对比
  • 基于 Apple Vision 的离线文字识别（OCR），支持中英文混排提取与一键复制
  • 自动识别选区内的二维码与条形码

  【长截图与精美加壳】
  • 框选区域后滚动页面，实时拼接超长网页与聊天记录
  • 内置多种渐变背景、圆角阴影与 MacBook / iMac / iPhone / iPad 设备外壳，一键生成适合演示与分享的展示图

  【高清录屏与快速剪辑】
  • 支持导出 MP4、MOV 与 GIF，可选帧率与画质
  • 同时录制系统声音、麦克风音频与摄像头画中画
  • 录制完成后支持点击波纹高亮与内置快速裁剪

  【隐私与原生体验】
  • 纯原生 Swift / SwiftUI / ScreenCaptureKit 构建，启动极快、占用极低
  • 完整遵循 macOS App Sandbox，无网络权限，100% 本地离线运行
  • 支持截图历史管理、自定义文件名模板、全局快捷键与快捷指令 / URL Scheme 自动化
  ```

### English (en-US)

- **Name (≤30 chars)**: `myShot - Capture & Record`
- **Subtitle (≤30 chars)**: `Fast, private macOS screenshots`
- **Promotional Text (≤170 chars)**:
  > Native macOS menu bar utility for screenshots, annotations, smart redaction, pinned images, scrolling capture, offline OCR, device mockups, and screen recording — 100% offline.
- **Keywords (≤100 chars)**:
  `screenshot,screen recorder,capture,annotate,ocr,pin,gif,scroll capture,redact,mockup,color picker`
- **Description**:
  ```text
  myShot is a fast, native macOS menu bar utility for screenshots and screen recording. No account, no telemetry, and no network access — every capture, recording, and OCR recognition stays strictly on your Mac.

  CAPTURE & ANNOTATE
  • Smart window snapping, area selection, full-screen, delayed capture, and repeat last region
  • Shapes, arrows, freehand pen, highlighter, step numbers, text, and pixel-accurate loupe with color picker
  • Mosaic, frosted blur, and on-device smart redaction to hide sensitive text in one click

  PIN & OFFLINE OCR
  • Pin any capture or clipboard image floating above all windows with zoom and opacity controls
  • On-device text recognition powered by Apple Vision — extract and copy text offline
  • Automatic QR code and barcode detection right inside the capture overlay

  SCROLLING CAPTURE & DEVICE FRAMES
  • Stitch long webpages and documents seamlessly as you scroll
  • Frame screenshots with rounded corners, soft shadows, curated gradient backdrops, and MacBook / iMac / iPhone / iPad mockups

  SCREEN RECORDING & TRIMMING
  • Record any area to MP4, MOV, or GIF with configurable frame rate and quality
  • Capture system audio, microphone input, camera picture-in-picture, and click highlights
  • Trim finished MP4/MOV recordings right from the post-capture thumbnail

  NATIVE & PRIVATE BY DESIGN
  • Built natively with Swift, SwiftUI, AppKit, ScreenCaptureKit, Vision, and AVFoundation
  • Fully sandboxed with zero network permissions — works 100% offline
  • Includes local capture history, filename templates, global hotkeys, and Shortcuts / URL Scheme automation
  ```

### 繁體中文（zh-Hant）

- **名稱（≤30 字元）**：`myShot - 截圖、標註與錄影`
- **副標題（≤30 字元）**：`原生輕快、離線隱私、一次到位`
- **關鍵字（≤100 字元）**：
  `截圖,螢幕錄影,長截圖,貼圖,標註,馬賽克,打碼,OCR,文字辨識,GIF,取色,效率`

---

## 4. 审核备注（App Review Notes — 建议英文填写）

直接复制到 App Store Connect 的 **App Review Information → Notes**：

```text
myShot is a macOS menu bar utility (LSUIElement = true) for taking screenshots, annotating images, pinning captures on screen, offline OCR, and screen recording.

How to test:
1. On first launch, a Welcome window appears automatically to guide Screen Recording permission setup and display default hotkeys.
2. After closing the Welcome window, click the myShot icon in the top macOS menu bar (or use the global shortcut Option+A) to start a capture, scrolling capture, OCR, or screen recording.
3. Choose "Settings…" from the menu bar icon to configure save folders (via NSOpenPanel with security-scoped bookmarks), hotkeys, recording options, and permissions.

Permissions note:
- Screen Recording (ScreenCaptureKit): required for capturing screenshots, scrolling captures, and screen recordings.
- Microphone & Camera: optional, requested only when the user enables microphone audio or camera Picture-in-Picture during screen recording.
- User-selected files & app-scoped bookmarks: optional, used only when the user chooses an external save folder in Settings; by default files save inside the app's sandbox container.
- No account or login is required, and this Mac App Store build makes zero network requests.
```

---

## 5. 上架前最终检查清单

- [ ] 将当前改动推送到 GitHub `main` 分支，确认 `https://xmllein.github.io/myShot/privacy.html` 可正常打开
- [ ] 在本地运行 `open dist-mas/myShot.app` 实测：截图保存、设置中「选择…」授权桌面目录并重启后再次保存、手动滚动长截图、录屏及剪辑
- [ ] 使用 `myShotMAS.xcodeproj` 在 Xcode 中 **Product → Archive → Distribute App → App Store Connect**
- [ ] 上传 `dist-mas/screenshots/` 中的 `2560×1600` Mac App Store 展示截图（可按需替换为真机实拍图）
- [ ] 提交审核
