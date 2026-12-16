<div align="center">

<img src="./assets/macos/AppIcon.png" alt="myShot" width="128" height="128" />

# myShot

**快速、轻量、本地优先的开源 macOS 截图、标注、贴图、滚动长截图、离线 OCR 与录屏工具 —— 100% 原生 Swift 构建。**

[![CI](https://github.com/xmllein/myShot/actions/workflows/ci.yml/badge.svg)](https://github.com/xmllein/myShot/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/xmllein/myShot)](https://github.com/xmllein/myShot/releases)
[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 5.10](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT / Apache-2.0](https://img.shields.io/badge/License-MIT%20%2F%20Apache--2.0-blue.svg)](#开源协议)
[![默认不联网](https://img.shields.io/badge/隐私-默认不联网-2EA44F)](#隐私与本地优先)

[English](./README.md) | **简体中文**

</div>

---

## 为什么选择 myShot？

- **默认保护隐私**：默认不联网，不需要账号，没有遥测，不上传任何内容。截图、录屏与中英文 OCR 全部在你的 Mac 上完成。唯一的网络请求是可选的检查更新，默认关闭。
- **100% 原生 Apple 技术栈**：完全基于 `SwiftUI`、`AppKit`、`ScreenCaptureKit`、`CoreImage`、`Vision` 与 `AVFoundation` 开发，零 Electron 冗余，Release 产物仅约 1–3 MB，启动极速。
- **纯键盘高效流**：所有截图模式、矢量标注工具、色值复制与导出操作均支持全局快捷键或单键直达。
- **内置中英文双语与引导首页**：原生偏好设置新增「快速上手」引导页，并支持一键切换「跟随系统 / 简体中文 / English」。

---

## 核心功能一览

| 模块 | 功能亮点 |
| :--- | :--- |
| **多显示器 Retina 截图** | 基于 `ScreenCaptureKit` 并发捕获所有屏幕，完整保留各屏 DPI 缩放；支持悬停自动吸附窗口、`⇧+点击` 多窗口组合、上次区域复现、光标下窗口直截与倒计时 HUD。 |
| **矢量标注与智能打码** | 支持可二次编辑的矩形、椭圆、箭头、画笔、GPU `CoreImage` 马赛克、高亮、原生中文输入法文字与序号，并内置一键**本地智能打码（`I`）**，自动模糊邮箱、手机号、Token 与证件号。 |
| **带壳与渐变美化** | 内置 10 款高清矢量设备外壳（`MacBook Air 13"`、`MacBook Air M2`、`MacBook Pro 14"/16"`、`iMac 24"`、`Studio Display`、`iPhone 16 Pro`、`iPad Pro`、`macOS 窗口`、`纯渐变卡片`），支持透明 PNG 底或精选渐变背景、一键美化剪贴板图片与「去体验」快捷流。 |
| **置顶贴图与像素走查** | 无边框 `NSPanel` 跨桌面/全屏置顶悬浮窗；支持**直接矢量标注（`A`）**、半透明 **UI 像素对比模式（`C`）**、16px 对齐网格与十字坐标（`G`）、1px/10px 方向键微调、鼠标穿透及 25%–400% 缩放。 |
| **滚动长截图** | 实时纵向拼接引擎与侧边实时预览条；支持手动滑动触控板/滚轮，也支持可选的「自动滚轮」（需辅助功能权限）。 |
| **进阶录屏 / GIF** | 先设置后录制（`MP4` / `MOV` / `GIF`、15/30/60 fps），支持**麦克风 + 系统内音双轨混音**、**摄像头画中画（PiP）**、**按键与鼠标点击波纹高亮**，配合 3 秒倒计时 HUD 与紧凑控制条。 |
| **离线 OCR 与二维码识别** | 调用 Apple Vision 本地识别中英文（可编辑校对窗、可逆合并换行），并在截图浮层内**自动识别二维码 / 条形码**，支持一键复制或直接打开链接。 |
| **像素放大镜与取色器** | 辅助十字线 + 放大镜实时显示坐标、RGB 与 HEX；未框选时单键复制 `#HEX`、无 `#` HEX 或 `rgb(...)`。 |

---

## 截图工具栏功能说明

<p align="center">
  <img src="./assets/toolbar-guide-zh.png" alt="myShot 截图工具栏功能说明" width="100%" />
</p>

---

## 快捷键速查

### 全局快捷键

| 功能 | 快捷键 |
| :--- | :--- |
| 截图 | `⌥ A` |
| 截取上次区域 | `⌥ L` |
| 截取光标下窗口 | `⌥ Z` |
| 从剪贴板贴图 | `⌥ S` |
| 延时截图 | `⌥ D` |
| 截图 OCR | `⌥ O` |
| 开始 / 停止录屏 | `⌥ W` |
| 截图历史 | `⌥ H` |

### 截图浮层内快捷键

| 阶段 | 操作 | 快捷键 |
| :--- | :--- | :--- |
| **未框选状态** | 复制 `#HEX` / 无 `#` HEX / `rgb(...)` | `H`（或 `C`） / `⇧ H` / `R` |
| **未框选状态** | 多窗口组合选区 | `⇧ + 点击` |
| **标注工具** | 二次选中编辑 / 删除已绘制标注 | `V` / `Delete` |
| **标注工具** | 矩形 / 椭圆 / 箭头 / 画笔 | `R` / `E` / `A` / `P` |
| **标注工具** | 马赛克 / 高亮 / 文字 / 序号 | `M` / `H` / `X` / `N` |
| **标注工具** | 本地智能打码（自动模糊敏感信息） | `I` |
| **标注调参** | 实时调节线宽 / 字号 / 马赛克块大小 | 鼠标滚轮 / 双指上下滑 |
| **标注历史** | 撤销 / 重做 | `⌘ Z` / `⌘ ⇧ Z` |
| **快捷输出** | 复制 / 保存 / 贴图 / 取消 | `Enter` / `Space`（或 `⌘ S`） / `T` / `Esc` |
| **扩展模式** | 滚动长截图 / 区域录屏 / OCR 识字 | `S` / `W` / `O` |

### 悬浮贴图交互

| 操作 | 方式 |
| :--- | :--- |
| 缩放尺寸（25%–400%） | 鼠标滚轮 / 触控板双指滑动 |
| 调节透明度 | `⌘ + 滚轮` 或 鼠标悬停顶部滑条 |
| 贴图直接矢量标注 | `A`（支持 `⌘ Z` / `⌘ ⇧ Z` 撤销重做） |
| 半透明 UI 对比模式 / 对齐网格 | `C` / `G`（30%/50%/70% 预设与鼠标穿透） |
| 像素级位置微调（1px / 10px） | `← ↑ → ↓` / `⇧ + 方向键` |
| 重置 1:1 / 复制图片 | 右键菜单 |
| 关闭贴图 | 双击贴图 或 按 `Esc` |

---

## 快速开始

### 环境要求

- **macOS 13.0+**（推荐 macOS 14.0+ 以启用 `SCScreenshotManager`）
- **Swift 5.10+** / Xcode Command Line Tools

### 使用 Homebrew Cask 安装

```bash
brew tap xmllein/myshot https://github.com/xmllein/myShot
brew install --cask myshot
```

### 下载预编译安装包

前往 [GitHub Releases](https://github.com/xmllein/myShot/releases) 下载最新 **Apple Silicon（`arm64`）** 或 **Universal** `.dmg` / `.zip` 安装包。自 `v1.0.0` 起，官方安装包均已通过 **Apple Developer ID 正式签名与公证**，首次打开免除 Gatekeeper 拦截提示。

### 自动化联动（URL Scheme / 快捷指令 / Raycast）

- **URL Scheme**：支持 `myshot://capture`、`myshot://capture-last`、`myshot://capture-window`、`myshot://ocr`、`myshot://record`、`myshot://pin`、`myshot://delayed?seconds=3`、`myshot://beautify`、`myshot://history`。
- **macOS 快捷指令（Shortcuts）**：内置原生 `AppIntents`，在「快捷指令」App 中搜索 `myShot` 即可编排自动化工作流。
- **Raycast Script Commands**：将仓库内 [integrations/raycast](./integrations/raycast/README.md) 目录添加到 `Raycast → Extensions → Script Commands` 即可一键调用。

### 从源码构建、测试与运行

```bash
# 运行单元测试
swift test

# 构建、打包、签名并启动
./scripts/dev-app.sh
```

如需构建体积更小的 Release 版本（约 1–3 MB）：

```bash
MYSHOT_BUILD_CONFIG=release ./scripts/dev-app.sh
```

脚本会自动编译 `myshot`、打包 `.build/<config>/myShot.app`、执行代码签名（若本机存在 `"myShot Dev"` 证书将自动优先使用，否则使用临时签名 `-`）并启动至顶部菜单栏。

### macOS 系统权限说明

1. **录屏与系统录音** *（必需）*：
   前往 **系统设置 → 隐私与安全性 → 录屏与系统录音**，勾选 **myShot** 后重启应用。您也可以直接在应用内 **偏好设置 → 通用** 中一键检测与跳转授权。
2. **辅助功能** *（可选）*：
   仅在使用滚动长截图的「自动滚轮」或录屏时的「按键高亮」功能时需要；手动滑动触控板或鼠标滚轮进行长截图无需此权限。
3. **麦克风与摄像头** *（可选）*：
   仅在录屏时启用「麦克风 + 系统内音混音」或「摄像头画中画（PiP）」悬浮窗时需要。

---

## 项目结构

```text
myShot/
├── Package.swift                        # SwiftPM 配置（macOS 13+，原生系统框架）
├── assets/macos/Info.plist              # App Bundle 元信息与权限说明
├── scripts/dev-app.sh                   # 一键构建、打包、签名与启动脚本
├── scripts/release.sh                   # 发布打包脚本（DMG、ZIP 与 SHA256SUMS）
├── Tests/MyShotAppTests/                # XCTest 单元测试套件
└── Sources/MyShotApp/
    ├── MyShotApp.swift                  # 应用入口、菜单栏与核心流程调度
    ├── Models/
    │   ├── AppConfigStore.swift         # 本地 JSON 配置持久化与预设模型
    │   ├── ImageExportEngine.swift      # CoreImage/CoreGraphics 导出、带壳美化与马赛克
    │   └── L10n.swift                   # 零依赖中英文双语工具
    ├── Overlay/
    │   ├── CaptureOverlayWindow.swift   # 全屏截图画布、像素放大镜与矢量标注
    │   ├── OverlayToolbarView.swift     # 磨砂悬浮标注与动作工具栏
    │   ├── ScrollCaptureController.swift# 滚动长截图浮层与实时拼接预览条
    │   ├── RecordSessionController.swift# 录屏前置设置条与录制状态胶囊
    │   ├── RecordOverlays.swift         # 摄像头画中画、点击波纹与按键 HUD 浮层
    │   └── OCRResultWindow.swift        # 可编辑 Apple Vision OCR 结果窗
    ├── Pin/
    │   ├── PinWindowController.swift    # 置顶贴图窗、直接标注与 UI 像素对比模式
    │   └── CountdownHUDWindow.swift     # 半透明悬浮倒计时 HUD
    ├── Services/
    │   ├── ScreenCaptureService.swift   # ScreenCaptureKit 屏幕捕获与窗口枚举
    │   ├── ScreenRecorderService.swift  # 硬件加速 MP4/MOV/GIF 录屏与双轨混音
    │   ├── ScrollStitchEngine.swift     # 纵向重叠检测与图像拼接引擎
    │   ├── OCRService.swift             # 本地离线 Apple Vision 文字识别
    │   ├── BarcodeService.swift         # 本地离线 Apple Vision 二维码 / 条形码识别
    │   ├── SmartRedactService.swift     # 本地敏感信息智能打码引擎
    │   ├── HotkeyManager.swift          # Carbon 全局快捷键注册管理
    │   └── ClipboardService.swift       # 支持 Retina DPI 的剪贴板与文件保存
    └── Settings/
        └── PreferencesView.swift        # 原生 SwiftUI NavigationSplitView 偏好设置
```

本地配置文件路径：
```text
~/Library/Application Support/io.myshot.myShot/config.json
```

---

## 版本路线图

### v0.1.0
- [x] 多显示器 Retina 并发截图（`ScreenCaptureKit`）、窗口自动吸附与 `⇧+点击` 多窗口组合
- [x] 矢量标注、GPU `CoreImage` 马赛克、10 款高清矢量设备带壳美化与渐变/透明导出
- [x] 置顶悬浮贴图、滚动长截图、MP4/MOV/GIF 区域录屏、离线 Apple Vision OCR 与像素取色器
- [x] GitHub Releases 自动发布 **Apple Silicon（`arm64`）专用包** 与 **Universal 通用包**

### v0.2.0 — 效率与编辑体验打磨
- [x] 本地截图历史画廊（快速检索、二次编辑、重新贴图与一键清理）
- [x] 已绘制矢量标注二次选中编辑（支持拖拽移动、缩放与重新调整样式）
- [x] 自定义导出文件名模板与本地水印预设
- [x] 支持 Homebrew Cask 安装（`brew install --cask myshot`）

### v0.3.0 — 进阶录屏与本地智能工具
- [x] 录屏支持麦克风 + 系统内音双轨混音、摄像头画中画及按键/点击高亮提示
- [x] 截图浮层内本地二维码 / 条形码即时识别
- [x] 本地智能打码（一键自动识别并模糊邮箱、手机号、Token 等敏感信息）
- [x] 悬浮贴图直接标注与半透明对比模式（便于 UI 像素走查）

### v0.3.1 — 截图与标注交互打磨
- [x] 修复切换至任意标注工具后，选区内双击复制 / 贴图 / 保存不生效的问题

### v1.0.0 — 正式版与自动化生态
- [x] Apple Developer ID 正式签名与公证（Hardened Runtime + `notarytool` + `stapler`，免除 Gatekeeper 首次拦截提示）
- [x] 可选的应用内新版本检测（基于 GitHub Releases，默认关闭、不主动联网）
- [x] URL Scheme（`myshot://`）、macOS 快捷指令（`AppIntents` Shortcuts）与 Raycast Script Commands（`integrations/raycast/`）联动支持

### v1.0.1 — 权限体验优化
- [x] 优化首次录屏权限交互：直接交由 macOS 原生系统弹窗引导，不再额外弹出偏好设置窗口，并移除「快速上手」与偏好设置顶部重复的首次使用权限横幅

### v1.0.2 — 稳定性、性能与隐私加固
- [x] 含马赛克/智能打码的历史截图改为扁平化归档，不再保留未打码原图；新增运行时 ImageIO WebP 编码能力检测与 JPEG 透明底自动铺白
- [x] 历史记录、配置保存与手动导出全面移至后台队列减少主线程卡顿；多实例启动改为优雅交接（等待正在进行的录屏安全保存）；GIF 录屏增加 1 GiB 内存上限与真实帧间隔调度
- [x] 增强银行卡号 Luhn 校验智能打码、长驻运行每小时重检更新、URL 窗口截图完成提示，并修复 GitHub Actions Release 工作流

### v1.0.3 — 更新检测容错优化 *（当前版本）*
- [x] 应用内检查更新在遇到 GitHub 匿名 API 限流（HTTP `403` / `429`）时，自动降级至免限流的 `releases/latest` 重定向检测，解决共享代理出口 IP 下检查更新失败的问题

> 如果你有想要的功能或改进建议，欢迎提交 [GitHub Issue](https://github.com/xmllein/myShot/issues) 一起参与规划。

---

## 隐私与本地优先

myShot **默认不联网**，具体来说：

- **不需要账号，没有遥测，没有统计。**
- **所有处理都在本机完成**：截图、录屏、OCR、二维码识别和自动打码都使用系统自带的本地框架。
- **唯一可选的网络请求是检查更新**：默认关闭，只在你开启或点击「检查更新」时连接 GitHub，只发送版本号。
- **截图历史只存在本机**，位于 `~/Library/Application Support/io.myshot.myShot/`。打过码的截图不保留原图，可随时在「偏好设置 → 截图历史」中清空。
- **只在你操作时读取剪贴板**（从剪贴板贴图或加壳），不会在后台监听。
- **麦克风和摄像头**只在录屏并开启对应选项时使用，录屏悬浮条会显示它们是否开启。

在「偏好设置 → 通用 → 隐私」中可以查看这些说明并打开数据文件夹。

---

## 参与贡献与安全反馈

- 参与开发与提交 PR 请阅读 [CONTRIBUTING.md](./CONTRIBUTING.md)。
- 版本变更记录详见 [CHANGELOG.md](./CHANGELOG.md)。
- 社区互动请遵守 [CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md)。
- 若发现安全漏洞，请按 [SECURITY.md](./SECURITY.md) 的指引私下报告。

---

## 开源协议

本项目采用双协议开源，您可任选其一使用：

- **MIT License**（[LICENSE-MIT](./LICENSE-MIT)）
- **Apache License, Version 2.0**（[LICENSE-APACHE](./LICENSE-APACHE)）
