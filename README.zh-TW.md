<div align="center">

<img src="./assets/macos/AppIcon.png" alt="myShot" width="128" height="128" />

# myShot

**快速、重視隱私的 macOS 截圖與螢幕錄影工具。**
原生 Swift 打造，安裝檔約 4 MB，預設不連網。

[![CI](https://github.com/xmllein/myShot/actions/workflows/ci.yml/badge.svg)](https://github.com/xmllein/myShot/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/xmllein/myShot)](https://github.com/xmllein/myShot/releases)
[![macOS 13+](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift 5.10](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License: MIT / Apache-2.0](https://img.shields.io/badge/License-MIT%20%2F%20Apache--2.0-blue.svg)](#授權條款)
[![預設不連網](https://img.shields.io/badge/隱私-預設不連網-2EA44F)](#隱私)

[English](./README.md) | [简体中文](./README.zh-CN.md) | **繁體中文**

</div>

---

## 安裝

**Homebrew**

```bash
brew tap xmllein/myshot https://github.com/xmllein/myShot
brew install --cask myshot
```

**直接下載**：在 [GitHub Releases](https://github.com/xmllein/myShot/releases) 下載 Apple Silicon（`arm64`）或 Universal 版 `.dmg`。安裝檔已通過 Apple Developer ID 簽署與公證，開啟時不會出現安全警告。

系統需求：**macOS 13** 以上（建議 macOS 14+）。

---

## 為什麼選 myShot

- **預設保護隱私**：不需要帳號，沒有遙測，不上傳任何內容。截圖、錄影、文字辨識都在你的 Mac 上完成。唯一的網路請求是選用的檢查更新，預設關閉。[詳情](#隱私)
- **原生、輕巧**：採用 SwiftUI、AppKit、ScreenCaptureKit、Vision 與 AVFoundation，沒有 Electron，啟動即用。
- **鍵盤優先**：每種截圖模式、標註工具和輸出動作都有全域快速鍵或單鍵操作。
- **三種語言**：English、简体中文、繁體中文。預設跟隨系統，也可以在設定中隨時切換。

---

## 功能

| 功能 | 說明 |
| :--- | :--- |
| **截圖** | 多螢幕 Retina 截圖，滑過即吸附視窗，`⇧ + 點按` 多視窗截圖，截取上次區域、游標下視窗，延時截圖。 |
| **標註** | 矩形和橢圓（描邊或填滿）、箭頭、直線、畫筆、馬賽克、螢光筆、文字（支援中文輸入法，四種字型，可加描邊）、序號、像素尺規、聚光燈、放大鏡和表情符號。每個工具各自記住顏色和線寬，也可以單獨設定預設樣式；不常用的工具可以移出工具列。畫完仍可再編輯，也能打開任何圖片檔來標註。 |
| **自動打碼** | 按 `I` 自動遮蔽電子郵件、電話號碼、Token、密碼、身分證字號和信用卡號，在本機辨識。 |
| **外框** | 為截圖加上 MacBook、iMac、Studio Display、iPhone、iPad 或 macOS 視窗外框，搭配透明或漸層背景。 |
| **貼圖** | 讓截圖固定在所有桌面和全螢幕 App 之上，可縮放、調整透明度、直接標註、半透明比對加格線，或開啟點按穿透。 |
| **長截圖** | 手動捲動或自動捲動，即時預覽並拼接成一張長圖。 |
| **螢幕錄影** | MP4、MOV 最高 60 fps，GIF 最高 30 fps，可錄系統聲音、麥克風，支援攝影機子母畫面與按鍵、點按標示。 |
| **文字與 QR Code** | 辨識任意範圍的中文、英文、日文和韓文，截圖時自動讀取 QR Code 與條碼。 |
| **取色** | 單鍵複製任一像素的 `#HEX`、`HEX` 或 `rgb()`。 |
| **截圖歷史** | 搜尋過去的截圖，重新編輯標註或再次貼圖。 |
| **自動化** | URL Scheme、捷徑、Raycast。 |

<p align="center">
  <img src="./assets/toolbar-guide-zh-TW.png" alt="myShot 截圖工具列說明" width="100%" />
</p>

---

## 快速鍵

### 全域快速鍵

可在 *設定 → 快速鍵* 中修改：點一下快速鍵，再按下新的組合。

| 功能 | 快速鍵 |
| :--- | :--- |
| 截圖 | `⌃ ⇧ A` |
| 辨識文字 | `⌃ ⇧ O` |
| 開始 / 停止錄影 | `⌃ ⇧ W` |
| 從剪貼簿貼圖 | `⌃ ⇧ S` |
| 截取上次區域、截取游標下視窗、延時截圖、截圖歷史、全螢幕截圖、長截圖、給剪貼簿圖片加外框 | 預設未設定，可在設定中設定 |

預設使用 `⌃ ⇧`，因為 `⌥` 加字母會輸入字元（å、ß、ø…），設成全域快速鍵後這些字元就打不出來了。1.0.7 之前的預設值是 `⌥` 加字母，更新後會保留你原本的快速鍵。

### 截圖時

| 階段 | 操作 | 按鍵 |
| :--- | :--- | :--- |
| 框選前 | 複製顏色 `#HEX` / `HEX` / `rgb()`（截圖不會結束，按 `Esc` 離開） | `H`（或 `C`） / `⇧ H` / `R` |
| 框選前 | 選取多個視窗 | `⇧ + 點按` |
| 標註 | 選取 / 刪除標註 | `V` / `Delete` |
| 標註 | 矩形 / 橢圓 / 箭頭 / 畫筆 | `R` / `E` / `A` / `P` |
| 標註 | 馬賽克 / 螢光筆 / 文字 / 序號 | `M` / `H` / `X` / `N` |
| 標註 | 直線 / 尺規 | `L` / `U` |
| 標註 | 聚光燈 / 放大鏡 / 表情符號 | `F` / `Z` / `K` |
| 標註 | 自動打碼 | `I` |
| 標註 | 調整粗細、字體大小或馬賽克大小 | 捲動滑鼠滾輪 |
| 標註 | 還原 / 重做 | `⌘ Z` / `⌘ ⇧ Z` |
| 完成 | 複製 / 儲存 / 貼圖 / 取消 | `Enter` / `Space`（或 `⌘ S`） / `T` / `Esc` |
| 完成 | 另存新檔（選擇位置、檔名和格式） | `⌘ ⇧ S` |
| 完成 | 長截圖 / 錄影 / 辨識文字 | `S` / `W` / `O` |

### 貼圖

| 操作 | 方式 |
| :--- | :--- |
| 縮放（25%–400%） | 捲動滑鼠滾輪 |
| 不透明度 | `⌘ + 滾輪`，或拖移頂端滑桿 |
| 標註 | `A`（`⌘ Z` / `⌘ ⇧ Z` 還原 / 重做） |
| 比對模式 / 格線 | `C` / `G` |
| 移動 1px / 10px | 方向鍵 / `⇧ + 方向鍵` |
| 恢復大小 / 複製 | 按右鍵 |
| 把圖片拖到其他 App | `⌥ + 拖移` |
| 關閉 | 按兩下（可關閉）或 `Esc`；誤關可從選單列「重新打開關閉的貼圖」找回 |

### 截圖歷史

| 操作 | 方式 |
| :--- | :--- |
| 預覽 | `空白鍵`（快速查看） |
| 重新編輯 | 按兩下或 `Enter` |
| 選取 | 按一下、`⌘ + 按一下`、`⇧ + 按一下`、方向鍵、`⌘ A` |
| 刪除 / 還原 | `⌫` / `⌘ Z`（幾秒內） |
| 用到其他 App 裡 | 拖移縮圖 |
| 匯出到檔案夾 | `⌘ E` 或「匯出…」（匯出選取的截圖） |

---

## 隱私

myShot **預設不連網**：

- **不需要帳號，沒有遙測，沒有數據統計。**
- **所有處理都在本機完成**：截圖、錄影、OCR、QR Code 讀取和自動打碼都使用系統內建的本機框架。
- **唯一選用的網路請求是檢查更新**：預設關閉，只在你開啟或按下「檢查更新」時連線到 GitHub，而且只傳送版本號碼。
- **截圖歷史只存在本機**，位於 `~/Library/Application Support/io.myshot.myShot/`。打過碼的截圖不保留原圖，可隨時在「截圖歷史」視窗中清除。
- **只在你操作時讀取剪貼簿**（從剪貼簿貼圖或加外框），不會在背景監看。
- **麥克風和攝影機**只在錄影並開啟對應選項時使用，錄影工具列會顯示它們是否開啟。

「設定 → 通用 → 隱私」中也有這份說明，並可以打開資料所在的資料夾。

---

## 系統權限

| 權限 | 用途 |
| :--- | :--- |
| **螢幕與系統錄音**（必要） | 截圖與錄影。在「系統設定 → 隱私權與安全性」中勾選 myShot 後重新開啟 App；「設定 → 通用」可查看授權狀態。 |
| **輔助使用**（選用） | 長截圖的自動捲動。手動捲動不需要。 |
| **輸入監控**（選用） | 錄影時顯示按鍵。 |
| **麥克風 / 攝影機**（選用） | 錄影時開啟麥克風或攝影機子母畫面。 |

---

## 自動化

- **URL Scheme**：`myshot://capture`、`capture-last`、`capture-window`、`capture-fullscreen`、`ocr`、`record`、`pin`、`delayed?seconds=3`、`beautify`、`history`、`preferences?tab=record`
- **捷徑**：在「捷徑」App 中搜尋 `myShot`。
- **Raycast**：將 [integrations/raycast](./integrations/raycast/README.md) 加入「Raycast → Extensions → Script Commands」。

---

## 從原始碼建置

需要 Swift 5.10+（Xcode Command Line Tools）。

```bash
# 執行測試
swift test

# 建置、打包、簽署並啟動
./scripts/dev-app.sh

# 建置最佳化的 Release 版本（約 1–3 MB）
MYSHOT_BUILD_CONFIG=release ./scripts/dev-app.sh
```

`dev-app.sh` 會打包 `.build/<config>/myShot.app`。如果本機有 `myShot Dev` 憑證就用它簽署，否則使用臨時簽署，接著在選單列啟動 App。

<details>
<summary>專案結構</summary>

```text
myShot/
├── Package.swift                         # SwiftPM 設定（macOS 13+）
├── assets/macos/                         # Info.plist、圖示、權限設定與權限提示翻譯
├── scripts/                              # dev-app.sh、release.sh、update-homebrew-cask.sh
├── integrations/raycast/                 # Raycast 指令稿
├── Tests/MyShotAppTests/                 # XCTest 單元測試
└── Sources/MyShotApp/
    ├── MyShotApp.swift                   # App 進入點、選單列、截圖流程
    ├── Models/                           # 設定、截圖歷史、輸出引擎、多語系、快速鍵顯示
    ├── Overlay/                          # 截圖畫布、工具列、長截圖、錄影、OCR 視窗
    ├── Pin/                              # 貼圖視窗、倒數與提示浮層
    ├── Services/                         # 截圖、錄影、OCR、QR Code、打碼、快速鍵、更新
    └── Settings/                         # SwiftUI 設定與截圖歷史
```

設定檔位於 `~/Library/Application Support/io.myshot.myShot/config.json`。

</details>

---

## 版本紀錄

請見 [CHANGELOG.md](./CHANGELOG.md)。有新點子？歡迎提出 [GitHub Issue](https://github.com/xmllein/myShot/issues)。

---

## 參與貢獻與安全回報

- 開發環境與提交 PR：[CONTRIBUTING.md](./CONTRIBUTING.md)
- 社群守則：[CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md)
- 私下回報安全漏洞：[SECURITY.md](./SECURITY.md)

---

## 授權條款

可任選 [MIT License](./LICENSE-MIT) 或 [Apache License, Version 2.0](./LICENSE-APACHE)。
