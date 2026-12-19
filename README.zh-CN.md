<div align="center">

<img src="./assets/macos/AppIcon.png" alt="myShot" width="128" height="128" />

# myShot

**快速、注重隐私的 macOS 截图与录屏工具。**
原生 Swift 构建，安装包约 4 MB，默认不联网。

[![CI](https://github.com/xmllein/myShot/actions/workflows/ci.yml/badge.svg)](https://github.com/xmllein/myShot/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/xmllein/myShot)](https://github.com/xmllein/myShot/releases)
[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 5.10](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT / Apache-2.0](https://img.shields.io/badge/License-MIT%20%2F%20Apache--2.0-blue.svg)](#开源协议)
[![默认不联网](https://img.shields.io/badge/隐私-默认不联网-2EA44F)](#隐私)

[English](./README.md) | **简体中文** | [繁體中文](./README.zh-TW.md)

</div>

---

## 安装

**Homebrew**

```bash
brew tap xmllein/myshot https://github.com/xmllein/myShot
brew install --cask myshot
```

**直接下载**：在 [GitHub Releases](https://github.com/xmllein/myShot/releases) 下载 Apple Silicon（`arm64`）或 Universal 版 `.dmg`。安装包已通过 Apple Developer ID 签名和公证，打开时不会有安全提示。

系统要求：**macOS 13** 及以上（推荐 macOS 14+）。

---

## 为什么选 myShot

- **默认保护隐私**：不需要账号，没有遥测，不上传任何内容。截图、录屏、文字识别都在你的 Mac 上完成。唯一的网络请求是可选的检查更新，默认关闭。[详情](#隐私)
- **原生、小巧**：基于 SwiftUI、AppKit、ScreenCaptureKit、Vision 和 AVFoundation，没有 Electron，秒开。
- **键盘优先**：每种截图模式、标注工具和输出操作都有全局快捷键或单键。
- **三种语言**：English、简体中文、繁體中文。默认跟随系统，也可以在设置里随时切换。

---

## 功能

| 功能 | 说明 |
| :--- | :--- |
| **截图** | 多显示器 Retina 截图，悬停吸附窗口，`⇧ + 点击` 多窗口截图，截取上次区域、光标下窗口，延时截图。 |
| **标注** | 矩形和椭圆（描边或填充）、箭头、直线、画笔、马赛克、高亮、文字（支持中文输入法，四种字体，可加描边）、序号、像素标尺、聚光灯、放大镜和表情。每个工具各自记住颜色和线宽，也可以单独设默认样式；不常用的工具可以收出工具栏。画完仍可再编辑，也能打开任意图片文件来标注。 |
| **自动打码** | 按 `I` 自动给邮箱、手机号、Token、密码、身份证号和银行卡号打码，在本机识别。 |
| **带壳** | 给截图加上 MacBook、iMac、Studio Display、iPhone、iPad 或 macOS 窗口外壳，配透明或渐变背景。 |
| **贴图** | 截图置顶在所有桌面和全屏应用之上，可缩放、调透明度、直接标注、半透明对比加网格，或开启点击穿透。 |
| **长截图** | 手动滚动或自动滚动，实时预览并拼成一张长图。 |
| **录屏** | MP4、MOV 最高 60 fps，GIF 最高 30 fps，可录系统声音、麦克风，支持摄像头画中画和按键、点击高亮。 |
| **文字与二维码** | 识别任意区域的中文、英文、日文和韩文，截图时自动识别二维码和条形码。 |
| **取色** | 单键复制任意像素的 `#HEX`、`HEX` 或 `rgb()`。 |
| **截图历史** | 搜索历史截图，重新编辑标注或再次贴图。 |
| **自动化** | URL Scheme、快捷指令、Raycast。 |

<p align="center">
  <img src="./assets/toolbar-guide-zh.png" alt="myShot 截图工具栏说明" width="100%" />
</p>

---

## 快捷键

### 全局快捷键

可在 *设置 → 快捷键* 中修改：点击快捷键，再按下新的组合。

| 功能 | 快捷键 |
| :--- | :--- |
| 截图 | `⌃ ⇧ A` |
| 识别文字 | `⌃ ⇧ O` |
| 开始 / 停止录屏 | `⌃ ⇧ W` |
| 从剪贴板贴图 | `⌃ ⇧ S` |
| 截取上次区域、截取光标下窗口、延时截图、截图历史、全屏截图、长截图、给剪贴板图片加壳 | 默认未设置，可在设置中设置 |

默认用 `⌃ ⇧`，因为 `⌥` 加字母会输入字符（å、ß、ø…），设成全局快捷键后这些字符就打不出来了。1.0.7 之前的默认值是 `⌥` 加字母，升级后保留你原来的快捷键。

### 截图时

| 阶段 | 操作 | 按键 |
| :--- | :--- | :--- |
| 框选前 | 复制颜色 `#HEX` / `HEX` / `rgb()`（截图不会结束，按 `Esc` 退出） | `H`（或 `C`） / `⇧ H` / `R` |
| 框选前 | 选择多个窗口 | `⇧ + 点击` |
| 标注 | 选择 / 删除标注 | `V` / `Delete` |
| 标注 | 矩形 / 椭圆 / 箭头 / 画笔 | `R` / `E` / `A` / `P` |
| 标注 | 马赛克 / 高亮 / 文字 / 序号 | `M` / `H` / `X` / `N` |
| 标注 | 直线 / 标尺 | `L` / `U` |
| 标注 | 聚光灯 / 放大镜 / 表情 | `F` / `Z` / `K` |
| 标注 | 自动打码 | `I` |
| 标注 | 调整粗细、字号或马赛克大小 | 滚动滚轮 |
| 标注 | 撤销 / 重做 | `⌘ Z` / `⌘ ⇧ Z` |
| 完成 | 复制 / 保存 / 贴图 / 取消 | `Enter` / `Space`（或 `⌘ S`） / `T` / `Esc` |
| 完成 | 另存为（选择位置、文件名和格式） | `⌘ ⇧ S` |
| 完成 | 长截图 / 录屏 / 识别文字 | `S` / `W` / `O` |

### 贴图

| 操作 | 方式 |
| :--- | :--- |
| 缩放（25%–400%） | 滚动滚轮 |
| 不透明度 | `⌘ + 滚轮`，或拖动顶部滑条 |
| 标注 | `A`（`⌘ Z` / `⌘ ⇧ Z` 撤销 / 重做） |
| 对比模式 / 网格 | `C` / `G` |
| 移动 1px / 10px | 方向键 / `⇧ + 方向键` |
| 恢复大小 / 复制 | 右键 |
| 把图片拖到其他应用 | `⌥ + 拖动` |
| 关闭 | 双击（可关闭）或 `Esc`；误关可从菜单栏“重新打开关闭的贴图”找回 |

### 截图历史

| 操作 | 方式 |
| :--- | :--- |
| 预览 | `空格`（快速查看） |
| 重新编辑 | 双击或 `Enter` |
| 选择 | 点击、`⌘ + 点击`、`⇧ + 点击`、方向键、`⌘ A` |
| 删除 / 撤销 | `⌫` / `⌘ Z`（几秒内） |
| 用到其他应用里 | 拖动缩略图 |
| 导出到文件夹 | `⌘ E` 或“导出…”（导出选中的截图） |

---

## 隐私

myShot **默认不联网**：

- **不需要账号，没有遥测，没有统计。**
- **所有处理都在本机完成**：截图、录屏、OCR、二维码识别和自动打码都使用系统自带的本地框架。
- **唯一可选的网络请求是检查更新**：默认关闭，只在你开启或点击「检查更新」时连接 GitHub，只发送版本号。
- **截图历史只存在本机**，位于 `~/Library/Application Support/io.myshot.myShot/`。打过码的截图不保留原图，可随时在「截图历史」窗口中清空。
- **只在你操作时读取剪贴板**（从剪贴板贴图或加壳），不会在后台监听。
- **麦克风和摄像头**只在录屏并开启对应选项时使用，录屏悬浮条会显示它们是否开启。

「设置 → 通用 → 隐私」里也有这份说明，并可以打开数据文件夹。

---

## 系统权限

| 权限 | 用途 |
| :--- | :--- |
| **录屏与系统录音**（必需） | 截图和录屏。在「系统设置 → 隐私与安全性」中勾选 myShot 后重启应用；「设置 → 通用」可查看授权状态。 |
| **辅助功能**（可选） | 长截图的自动滚动。手动滚动不需要。 |
| **输入监控**（可选） | 录屏时显示按键。 |
| **麦克风 / 摄像头**（可选） | 录屏时开启麦克风或摄像头画中画。 |

---

## 自动化

- **URL Scheme**：`myshot://capture`、`capture-last`、`capture-window`、`capture-fullscreen`、`ocr`、`record`、`pin`、`delayed?seconds=3`、`beautify`、`history`、`preferences?tab=record`
- **快捷指令**：在「快捷指令」App 中搜索 `myShot`。
- **Raycast**：把 [integrations/raycast](./integrations/raycast/README.md) 添加到「Raycast → Extensions → Script Commands」。

---

## 从源码构建

需要 Swift 5.10+（Xcode Command Line Tools）。

```bash
# 运行测试
swift test

# 构建、打包、签名并启动
./scripts/dev-app.sh

# 构建优化后的 Release 版本（约 1–3 MB）
MYSHOT_BUILD_CONFIG=release ./scripts/dev-app.sh
```

`dev-app.sh` 会打包 `.build/<config>/myShot.app`。如果本机有 `myShot Dev` 证书就用它签名，否则使用临时签名，然后在菜单栏启动应用。

<details>
<summary>项目结构</summary>

```text
myShot/
├── Package.swift                         # SwiftPM 配置（macOS 13+）
├── assets/macos/                         # Info.plist、图标、权限配置与权限弹窗翻译
├── scripts/                              # dev-app.sh、release.sh、update-homebrew-cask.sh
├── integrations/raycast/                 # Raycast 脚本命令
├── Tests/MyShotAppTests/                 # XCTest 单元测试
└── Sources/MyShotApp/
    ├── MyShotApp.swift                   # 应用入口、菜单栏、截图流程
    ├── Models/                           # 配置、截图历史、导出引擎、多语言、快捷键显示
    ├── Overlay/                          # 截图画布、工具栏、长截图、录屏、OCR 窗口
    ├── Pin/                              # 贴图窗口、倒计时与提示浮层
    ├── Services/                         # 截屏、录屏、OCR、二维码、打码、快捷键、更新
    └── Settings/                         # SwiftUI 设置与截图历史
```

配置文件位于 `~/Library/Application Support/io.myshot.myShot/config.json`。

</details>

---

## 版本记录

见 [CHANGELOG.md](./CHANGELOG.md)。有新想法？欢迎提交 [GitHub Issue](https://github.com/xmllein/myShot/issues)。

---

## 参与贡献与安全反馈

- 开发环境与提交 PR：[CONTRIBUTING.md](./CONTRIBUTING.md)
- 社区准则：[CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md)
- 私下报告安全漏洞：[SECURITY.md](./SECURITY.md)

---

## 开源协议

可任选 [MIT License](./LICENSE-MIT) 或 [Apache License, Version 2.0](./LICENSE-APACHE)。
