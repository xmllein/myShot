/**
 * myShot Official Website Script
 * ============================================================
 * 配置说明：只需修改下方 SITE_CONFIG.githubOwner 为你的 GitHub 用户名，
 * 页面内所有 GitHub 链接、Homebrew 命令以及最新版 Release 下载按钮都会自动联动更新。
 */
const SITE_CONFIG = {
  githubOwner: 'xmllein',
  githubRepo: 'myShot',
  fallbackVersion: 'v1.0.8',
};

const I18N = {
  'zh-CN': {
    'meta.title': 'myShot — 快速、注重隐私的 macOS 截图与录屏工具',
    'meta.description':
      'myShot 是免费开源的 macOS 截图与录屏工具：标注、自动打码、置顶贴图、长截图、离线文字识别、设备外壳和录屏。原生 Swift，安装包约 4 MB，不需要账号，默认不联网。',
    'nav.features': '功能',
    'nav.beautify': '带壳美化',
    'nav.shortcuts': '快捷键',
    'nav.opensource': '开源与隐私',
    'nav.faq': '常见问题',
    'nav.download': '下载',
    'nav.getApp': '免费下载',
    'nav.menu': '菜单',
    'nav.menuAria': '打开导航菜单',

    'hero.pill': '原生 Swift · macOS 13+ · 免费开源',
    'hero.titleLine1': '为 macOS 打造的',
    'hero.titleLine2': '快速截图与录屏工具',
    'hero.subtitle':
      '按 ⌃⇧A 开始截图：标注、打码、贴图、长截图、识别文字和录屏都在同一个浮层里完成。安装包约 4 MB，不需要账号，所有处理都在你的 Mac 上进行。',
    'hero.downloadBtn': '下载 macOS 版',
    'hero.githubBtn': '在 GitHub 查看源码',

    'metrics.size': '安装包体积',
    'metrics.network': '遥测与账号',
    'metrics.frames': '种设备外壳',
    'metrics.record': '录屏最高帧率',

    'stage.ocrTitle': '离线识别文字',
    'stage.ocrBody': '在本机识别中、英、日、韩文，校对后一键复制。',
    'stage.pinTitle': '置顶贴图',
    'stage.opacity': '透明度',

    'features.eyebrow': '功能',
    'features.title': '截图前后要做的事，都在这里',
    'features.desc':
      '截图、标注、打码、贴图、长截图、录屏和文字识别，都用系统自带的框架在本机完成。',

    'feat.capture.title': '截图',
    'feat.capture.desc':
      '支持多显示器和 Retina。悬停自动吸附窗口，⇧ + 点击选多个窗口；也可以截取上次区域、光标下的窗口、全屏，或延时截图。选区能按比例、常用尺寸或输入像素值精确调整。',
    'feat.capture.tag1': '延时截图',
    'feat.capture.tag2': '1:1 · 16:9 · 自定义尺寸',
    'feat.annotate.title': '标注与自动打码',
    'feat.annotate.desc':
      '矩形、椭圆、箭头、画笔、马赛克（可换成毛玻璃）、高亮、文字（支持中文输入法）和序号，画完还能再改，滚轮调粗细和字号。按 I 自动给邮箱、手机号、Token、密码、身份证号和银行卡号打码。',
    'feat.pin.title': '置顶贴图',
    'feat.pin.desc':
      '把截图钉在所有桌面和全屏应用之上，可缩放、调透明度、直接标注，或开启点击穿透。对比模式（C）把设计稿半透明叠在页面上，配合网格（G）和 1 px 微调做像素走查。',
    'feat.scroll.title': '长截图',
    'feat.scroll.desc':
      '手动滚动就能拼接，侧边实时预览；允许辅助功能权限后也可以自动滚动。拼好后可以复制、保存、贴图或识别文字。',
    'feat.record.title': '录屏与 GIF',
    'feat.record.desc':
      'MP4、MOV 最高 60 fps，GIF 最高 30 fps。可录系统声音和麦克风，支持摄像头画中画、按键和点击高亮。MP4 和 MOV 录完可以直接剪掉开头和结尾。',
    'feat.ocr.title': '识别文字和二维码',
    'feat.ocr.desc':
      '用 Apple Vision 在本机识别中、英、日、韩文，结果可以校对、合并换行后复制，识别过的文字还能在截图历史里搜到。截图时自动识别二维码和条形码，一键复制或打开链接。',
    'feat.picker.title': '取色与三种语言',
    'feat.picker.desc':
      '放大镜实时显示坐标和颜色，框选前按一个键复制 #HEX、HEX 或 rgb()。界面支持简体中文、繁體中文和 English，默认跟随系统。',
    'feat.history.title': '截图历史与自动化',
    'feat.history.desc':
      '从菜单栏打开截图历史：搜索（包括识别过的文字）、按空格快速查看、重新编辑标注、再次贴图或批量导出，记录只保存在本机。也可以用 URL Scheme、快捷指令或 Raycast 触发截图、识别文字和录屏。',
    'feat.history.tag': '快捷指令',

    'beautify.eyebrow': '带壳美化',
    'beautify.title': '给截图加上设备外壳和背景',
    'beautify.desc':
      '写更新日志、文档或发社交媒体时，把截图或剪贴板图片放进 MacBook、iMac、Studio Display、iPhone、iPad 或 macOS 窗口，配上渐变或透明背景，还能加圆角、阴影和水印。设置里能实时预览效果。',
    'beautify.macosWindow': 'macOS 窗口',
    'beautify.gradientOnly': '纯渐变卡片',
    'beautify.backdrop': '背景：',

    'shortcuts.eyebrow': '快捷键',
    'shortcuts.title': '大部分操作只需要一个键',
    'shortcuts.desc': '全局快捷键可以在设置中修改。截图时按 ? 随时查看全部按键。',
    'shortcuts.note': '1.0.7 起默认使用 ⌃⇧。更早的版本默认是 ⌥ 加字母，升级后保留你原来的快捷键。',
    'shortcuts.tabGlobal': '全局',
    'shortcuts.tabOverlay': '截图时',
    'shortcuts.tabPin': '贴图',

    'sc.area': '截图',
    'sc.pin': '从剪贴板贴图',
    'sc.ocr': '识别文字',
    'sc.record': '开始 / 停止录屏',
    'sc.hex': '复制颜色（#HEX / HEX / rgb）',
    'sc.multi': '选择多个窗口',
    'sc.select': '选择 / 删除标注',
    'sc.shapes': '矩形 / 椭圆 / 箭头 / 画笔',
    'sc.tools': '马赛克 / 高亮 / 文字 / 序号',
    'sc.redact': '自动打码',
    'sc.width': '调整粗细、字号',
    'sc.wheel': '滚轮',
    'sc.undo': '撤销 / 重做',
    'sc.export': '复制 / 保存 / 贴图 / 取消',
    'sc.saveAs': '另存为',
    'sc.modes': '长截图 / 录屏 / 识别文字',
    'sc.help': '查看全部按键',
    'sc.zoom': '缩放（25%–400%）',
    'sc.scrollKey': '滚轮 / 双指',
    'sc.opacity': '透明度',
    'sc.scrollShort': '滚轮',
    'sc.annotate': '直接标注',
    'sc.compare': '对比模式 / 网格',
    'sc.nudge': '移动 1 px / 10 px',
    'sc.arrows': '方向键',
    'sc.dragOut': '拖到其他应用',
    'sc.drag': '拖动',
    'sc.reset': '恢复原始大小 / 复制',
    'sc.rightClick': '右键',
    'sc.close': '关闭贴图',
    'sc.dblClick': '双击',

    'oss.eyebrow': '开源与隐私',
    'oss.title': '代码公开，数据留在你的 Mac 上',
    'oss.desc':
      'myShot 以 MIT 和 Apache-2.0 双协议开源。没有账号、订阅和广告，默认不联网。你可以审阅全部源码，也可以自己编译。',
    'oss.localPill': '默认不联网',
    'oss.c1.title': '没有遥测，默认不联网',
    'oss.c1.desc':
      '截图、录屏、识别结果和设置都只保存在本机。唯一的网络请求是可选的检查更新：默认关闭，只发送版本号。',
    'oss.c2.title': '只用 Apple 原生框架',
    'oss.c2.desc':
      '没有 Electron 或其他跨平台运行时，只用系统自带的 SwiftUI、AppKit、ScreenCaptureKit、CoreImage、Vision 和 AVFoundation。',
    'oss.c3.title': '欢迎参与',
    'oss.c3.desc': '欢迎提交 Issue、功能建议和 Pull Request。双协议授权允许个人和商业项目自由使用和修改。',

    'faq.eyebrow': '常见问题',
    'faq.title': '安装前常问的问题',
    'faq.q1': '打开时会有安全提示吗？',
    'faq.a1': '不会。安装包经过 Apple Developer ID 签名和公证。',
    'faq.q2': '需要哪些权限？',
    'faq.a2':
      '截图和录屏需要「录屏与系统录音」权限，允许后重新打开 myShot。辅助功能（长截图自动滚动）、输入监控（录屏时显示按键）、麦克风和摄像头都是可选的，只在用到时才需要。',
    'faq.q3': '支持 Intel Mac 吗？',
    'faq.a3': '支持，下载 Universal 版即可。Apple Silicon 专用版体积更小。系统需要 macOS 13 或更新版本。',
    'faq.q4': '会联网吗？数据存在哪里？',
    'faq.a4':
      '默认不联网，没有账号和统计。截图历史和设置保存在 ~/Library/Application Support/io.myshot.myShot/。检查更新是可选的，默认关闭，只发送版本号。',
    'faq.q5': '可以改快捷键吗？',
    'faq.a5': '可以。在「设置 → 快捷键」中点击快捷键，再按下新的组合。截图时按 ? 可以查看全部按键。',
    'faq.q6': '怎么卸载？',
    'faq.a6':
      '把 myShot 拖进废纸篓即可。用 Homebrew 安装的，运行 brew uninstall --zap --cask myshot 会同时删除设置和截图历史。',

    'dl.eyebrow': '下载',
    'dl.title': '下载 myShot',
    'dl.desc':
      '需要 macOS 13 或更新版本。Apple Silicon 专用版体积更小，Intel Mac 请下载 Universal 版。安装包已签名和公证。',
    'dl.metaDefault': 'Apple Silicon 与 Universal 安装包，来自 GitHub Releases',
    'dl.downloadArm64': '下载 Apple Silicon 版',
    'dl.downloadUniversal': 'Universal 版（含 Intel）',
    'dl.allReleases': '全部版本',
    'dl.brewTitle': '用 Homebrew 安装',
    'dl.copy': '复制命令',
    'dl.copied': '已复制 ✓',
    'dl.permNote': '首次打开后，在「系统设置 → 隐私与安全性 → 录屏与系统录音」中允许 myShot。',
    'dl.sourcePrefix': '想自己编译？参见',
    'dl.sourceLink': 'README 中的「从源码构建」',

    'footer.license': 'MIT / Apache-2.0 开源项目',
    'footer.privacy': '隐私政策',
    'footer.backTop': '返回顶部 ↑',
  },

  'zh-TW': {
    'meta.title': 'myShot — 快速、重視隱私的 macOS 截圖與螢幕錄影工具',
    'meta.description':
      'myShot 是免費開源的 macOS 截圖與螢幕錄影工具：標註、自動遮蔽、置頂貼圖、長截圖、離線文字辨識、裝置外框與錄影。原生 Swift，安裝檔約 4 MB，不需要帳號，預設不連網。',
    'nav.features': '功能',
    'nav.beautify': '外框美化',
    'nav.shortcuts': '快速鍵',
    'nav.opensource': '開源與隱私',
    'nav.faq': '常見問題',
    'nav.download': '下載',
    'nav.getApp': '免費下載',
    'nav.menu': '選單',
    'nav.menuAria': '開啟導覽選單',

    'hero.pill': '原生 Swift · macOS 13+ · 免費開源',
    'hero.titleLine1': '為 macOS 打造的',
    'hero.titleLine2': '快速截圖與錄影工具',
    'hero.subtitle':
      '按 ⌃⇧A 開始截圖：標註、遮蔽、貼圖、長截圖、辨識文字和錄影都在同一個浮層裡完成。安裝檔約 4 MB，不需要帳號，所有處理都在你的 Mac 上進行。',
    'hero.downloadBtn': '下載 macOS 版',
    'hero.githubBtn': '在 GitHub 查看原始碼',

    'metrics.size': '安裝檔大小',
    'metrics.network': '遙測與帳號',
    'metrics.frames': '種裝置外框',
    'metrics.record': '錄影最高影格速率',

    'stage.ocrTitle': '離線辨識文字',
    'stage.ocrBody': '在本機辨識中、英、日、韓文，校對後一鍵複製。',
    'stage.pinTitle': '置頂貼圖',
    'stage.opacity': '透明度',

    'features.eyebrow': '功能',
    'features.title': '截圖前後要做的事，都在這裡',
    'features.desc':
      '截圖、標註、遮蔽、貼圖、長截圖、錄影和文字辨識，都用系統內建的框架在本機完成。',

    'feat.capture.title': '截圖',
    'feat.capture.desc':
      '支援多螢幕和 Retina。滑過即吸附視窗，⇧ + 按一下選取多個視窗；也可以截取上次區域、游標下的視窗、全螢幕，或延時截圖。選取範圍能依比例、常用尺寸或輸入像素值精確調整。',
    'feat.capture.tag1': '延時截圖',
    'feat.capture.tag2': '1:1 · 16:9 · 自訂尺寸',
    'feat.annotate.title': '標註與自動遮蔽',
    'feat.annotate.desc':
      '矩形、橢圓、箭頭、畫筆、馬賽克（可換成毛玻璃）、螢光筆、文字（支援中文輸入法）和序號，畫完還能再改，滾輪調整粗細和字體大小。按 I 自動遮蔽電子郵件、手機號碼、Token、密碼、身分證字號和卡號。',
    'feat.pin.title': '置頂貼圖',
    'feat.pin.desc':
      '把截圖固定在所有桌面和全螢幕 App 之上，可縮放、調整透明度、直接標註，或開啟點按穿透。比對模式（C）把設計稿半透明疊在頁面上，搭配格線（G）和 1 px 微調做像素檢查。',
    'feat.scroll.title': '長截圖',
    'feat.scroll.desc':
      '手動捲動就能拼接，側邊即時預覽；允許輔助使用權限後也可以自動捲動。拼好後可以複製、儲存、貼圖或辨識文字。',
    'feat.record.title': '錄影與 GIF',
    'feat.record.desc':
      'MP4、MOV 最高 60 fps，GIF 最高 30 fps。可錄系統聲音和麥克風，支援攝影機子母畫面、按鍵和點按標示。MP4 和 MOV 錄完可以直接修剪開頭和結尾。',
    'feat.ocr.title': '辨識文字和 QR Code',
    'feat.ocr.desc':
      '用 Apple Vision 在本機辨識中、英、日、韓文，結果可以校對、合併換行後複製，辨識過的文字也能在截圖歷史中搜尋。截圖時自動讀取 QR Code 和條碼，一鍵複製或開啟連結。',
    'feat.picker.title': '取色與三種語言',
    'feat.picker.desc':
      '放大鏡即時顯示座標和顏色，框選前按一個鍵複製 #HEX、HEX 或 rgb()。介面支援简体中文、繁體中文和 English，預設跟隨系統。',
    'feat.history.title': '截圖歷史與自動化',
    'feat.history.desc':
      '從選單列打開截圖歷史：搜尋（包括辨識過的文字）、按空白鍵快速查看、重新編輯標註、再次貼圖或批次匯出，紀錄只存在本機。也可以用 URL Scheme、捷徑或 Raycast 觸發截圖、辨識文字和錄影。',
    'feat.history.tag': '捷徑',

    'beautify.eyebrow': '外框美化',
    'beautify.title': '為截圖加上裝置外框和背景',
    'beautify.desc':
      '寫更新紀錄、文件或發社群貼文時，把截圖或剪貼簿圖片放進 MacBook、iMac、Studio Display、iPhone、iPad 或 macOS 視窗，搭配漸層或透明背景，還能加圓角、陰影和浮水印。設定中可即時預覽效果。',
    'beautify.macosWindow': 'macOS 視窗',
    'beautify.gradientOnly': '純漸層卡片',
    'beautify.backdrop': '背景：',

    'shortcuts.eyebrow': '快速鍵',
    'shortcuts.title': '大部分操作只需要一個鍵',
    'shortcuts.desc': '全域快速鍵可以在設定中修改。截圖時按 ? 隨時查看全部按鍵。',
    'shortcuts.note': '1.0.7 起預設使用 ⌃⇧。更早的版本預設是 ⌥ 加字母，升級後會保留你原來的快速鍵。',
    'shortcuts.tabGlobal': '全域',
    'shortcuts.tabOverlay': '截圖時',
    'shortcuts.tabPin': '貼圖',

    'sc.area': '截圖',
    'sc.pin': '從剪貼簿貼圖',
    'sc.ocr': '辨識文字',
    'sc.record': '開始 / 停止錄影',
    'sc.hex': '複製顏色（#HEX / HEX / rgb）',
    'sc.multi': '選取多個視窗',
    'sc.select': '選取 / 刪除標註',
    'sc.shapes': '矩形 / 橢圓 / 箭頭 / 畫筆',
    'sc.tools': '馬賽克 / 螢光筆 / 文字 / 序號',
    'sc.redact': '自動遮蔽',
    'sc.width': '調整粗細、字體大小',
    'sc.wheel': '滾輪',
    'sc.undo': '還原 / 重做',
    'sc.export': '複製 / 儲存 / 貼圖 / 取消',
    'sc.saveAs': '另存新檔',
    'sc.modes': '長截圖 / 錄影 / 辨識文字',
    'sc.help': '查看全部按鍵',
    'sc.zoom': '縮放（25%–400%）',
    'sc.scrollKey': '滾輪 / 雙指',
    'sc.opacity': '透明度',
    'sc.scrollShort': '滾輪',
    'sc.annotate': '直接標註',
    'sc.compare': '比對模式 / 格線',
    'sc.nudge': '移動 1 px / 10 px',
    'sc.arrows': '方向鍵',
    'sc.dragOut': '拖曳到其他 App',
    'sc.drag': '拖曳',
    'sc.reset': '恢復原始大小 / 複製',
    'sc.rightClick': '右鍵',
    'sc.close': '關閉貼圖',
    'sc.dblClick': '按兩下',

    'oss.eyebrow': '開源與隱私',
    'oss.title': '程式碼公開，資料留在你的 Mac 上',
    'oss.desc':
      'myShot 以 MIT 和 Apache-2.0 雙授權開源。沒有帳號、訂閱和廣告，預設不連網。你可以檢視全部原始碼，也可以自己編譯。',
    'oss.localPill': '預設不連網',
    'oss.c1.title': '沒有遙測，預設不連網',
    'oss.c1.desc':
      '截圖、錄影、辨識結果和設定都只存在本機。唯一的網路請求是選用的檢查更新：預設關閉，只傳送版本號碼。',
    'oss.c2.title': '只用 Apple 原生框架',
    'oss.c2.desc':
      '沒有 Electron 或其他跨平台執行環境，只用系統內建的 SwiftUI、AppKit、ScreenCaptureKit、CoreImage、Vision 和 AVFoundation。',
    'oss.c3.title': '歡迎參與',
    'oss.c3.desc': '歡迎提交 Issue、功能建議和 Pull Request。雙授權允許個人和商業專案自由使用和修改。',

    'faq.eyebrow': '常見問題',
    'faq.title': '安裝前常問的問題',
    'faq.q1': '打開時會有安全性警告嗎？',
    'faq.a1': '不會。安裝檔經過 Apple Developer ID 簽署和公證。',
    'faq.q2': '需要哪些權限？',
    'faq.a2':
      '截圖和錄影需要「螢幕與系統錄音」權限，允許後重新打開 myShot。輔助使用（長截圖自動捲動）、輸入監控（錄影時顯示按鍵）、麥克風和攝影機都是選用的，只在用到時才需要。',
    'faq.q3': '支援 Intel Mac 嗎？',
    'faq.a3': '支援，下載 Universal 版即可。Apple Silicon 專用版檔案更小。系統需要 macOS 13 或更新版本。',
    'faq.q4': '會連網嗎？資料存在哪裡？',
    'faq.a4':
      '預設不連網，沒有帳號和數據統計。截圖歷史和設定存在 ~/Library/Application Support/io.myshot.myShot/。檢查更新是選用的，預設關閉，只傳送版本號碼。',
    'faq.q5': '可以修改快速鍵嗎？',
    'faq.a5': '可以。在「設定 → 快速鍵」中按一下快速鍵，再按下新的組合。截圖時按 ? 可以查看全部按鍵。',
    'faq.q6': '怎麼解除安裝？',
    'faq.a6':
      '把 myShot 拖到垃圾桶即可。用 Homebrew 安裝的，執行 brew uninstall --zap --cask myshot 會一併刪除設定和截圖歷史。',

    'dl.eyebrow': '下載',
    'dl.title': '下載 myShot',
    'dl.desc':
      '需要 macOS 13 或更新版本。Apple Silicon 專用版檔案更小，Intel Mac 請下載 Universal 版。安裝檔已簽署和公證。',
    'dl.metaDefault': '來自 GitHub Releases 的 Apple Silicon 與 Universal 安裝檔',
    'dl.downloadArm64': '下載 Apple Silicon 版',
    'dl.downloadUniversal': 'Universal 版（含 Intel）',
    'dl.allReleases': '所有版本',
    'dl.brewTitle': '用 Homebrew 安裝',
    'dl.copy': '複製指令',
    'dl.copied': '已複製 ✓',
    'dl.permNote': '第一次打開後，在「系統設定 → 隱私權與安全性 → 螢幕與系統錄音」中允許 myShot。',
    'dl.sourcePrefix': '想自己編譯？請參閱',
    'dl.sourceLink': 'README 中的「從原始碼建置」',

    'footer.license': 'MIT / Apache-2.0 開源專案',
    'footer.privacy': '隱私權政策',
    'footer.backTop': '回到頂端 ↑',
  },

  en: {
    'meta.title': 'myShot — Fast, private screenshots and screen recording for macOS',
    'meta.description':
      'Free and open-source macOS app to capture, annotate, redact, pin, scroll-capture, read text, frame, and record. Native Swift, about a 4 MB download, no account, offline by default.',
    'nav.features': 'Features',
    'nav.beautify': 'Frames',
    'nav.shortcuts': 'Shortcuts',
    'nav.opensource': 'Privacy',
    'nav.faq': 'FAQ',
    'nav.download': 'Download',
    'nav.getApp': 'Download',
    'nav.menu': 'Menu',
    'nav.menuAria': 'Toggle navigation menu',

    'hero.pill': 'Native Swift · macOS 13+ · Free and open source',
    'hero.titleLine1': 'Screenshots and recording,',
    'hero.titleLine2': 'made fast for macOS.',
    'hero.subtitle':
      'Press ⌃⇧A to start: annotate, redact, pin, scroll-capture, read text, or record, all from one overlay. About a 4 MB download, no account, and everything runs on your Mac.',
    'hero.downloadBtn': 'Download for macOS',
    'hero.githubBtn': 'View on GitHub',

    'metrics.size': 'Download size',
    'metrics.network': 'Telemetry & accounts',
    'metrics.frames': 'Device frames',
    'metrics.record': 'Recording frame rate',

    'stage.ocrTitle': 'Offline text recognition',
    'stage.ocrBody': 'Reads Chinese, English, Japanese, and Korean on your Mac. Check it, then copy.',
    'stage.pinTitle': 'Pinned capture',
    'stage.opacity': 'Opacity',

    'features.eyebrow': 'Features',
    'features.title': 'Everything around a screenshot, in one app',
    'features.desc':
      'Capture, annotate, redact, pin, scroll-capture, record, and read text, all on your Mac with Apple’s built-in frameworks.',

    'feat.capture.title': 'Capture',
    'feat.capture.desc':
      'Works across displays at Retina resolution. Hover to snap to a window, ⇧-click to pick several, or capture the last area, the window under the cursor, the full screen, or on a timer. Set the selection to a ratio, a common size, or exact pixels.',
    'feat.capture.tag1': 'Timer',
    'feat.capture.tag2': '1:1 · 16:9 · Custom size',
    'feat.annotate.title': 'Annotate and redact',
    'feat.annotate.desc':
      'Rectangles, ellipses, arrows, pen, mosaic (or frosted glass), highlights, text (with input methods), and step numbers, all editable after drawing; scroll to change width and text size. Press I to cover emails, phone numbers, tokens, passwords, and ID and card numbers.',
    'feat.pin.title': 'Pins',
    'feat.pin.desc':
      'Keep a capture above every Space and full-screen app. Zoom it, fade it, annotate it, or let clicks pass through. Compare mode (C) lays a design over the page, with a grid (G) and 1 px nudging for pixel checks.',
    'feat.scroll.title': 'Scrolling capture',
    'feat.scroll.desc':
      'Scroll by hand and watch the stitched image grow in a side preview; with Accessibility allowed, myShot can scroll for you. Then copy, save, pin, or read the text.',
    'feat.record.title': 'Recording and GIF',
    'feat.record.desc':
      'MP4 and MOV up to 60 fps, GIF up to 30 fps, with system audio, microphone, camera picture-in-picture, and keystroke and click highlights. Trim the start and end of an MP4 or MOV right after recording.',
    'feat.ocr.title': 'Text and QR codes',
    'feat.ocr.desc':
      'Apple Vision reads Chinese, English, Japanese, and Korean on your Mac; correct the result, join lines, and copy. Recognized text is kept in History, so search finds it. QR codes and barcodes are found while you capture, ready to copy or open.',
    'feat.picker.title': 'Color picker and three languages',
    'feat.picker.desc':
      'The magnifier shows the position and color under the cursor; one key copies #HEX, HEX, or rgb(). The interface comes in English, Simplified Chinese, and Traditional Chinese, following your system.',
    'feat.history.title': 'History and automation',
    'feat.history.desc':
      'Open History from the menu bar to search past captures (recognized text included), preview them with Space, edit their annotations again, pin them, or export several at once. History stays on your Mac. Start captures, text recognition, and recordings from URL schemes, Shortcuts, or Raycast.',
    'feat.history.tag': 'Shortcuts app',

    'beautify.eyebrow': 'Frames',
    'beautify.title': 'Put your screenshot in a device frame',
    'beautify.desc':
      'For release notes, docs, or posts: place a capture or clipboard image in a MacBook, iMac, Studio Display, iPhone, iPad, or macOS window, on a gradient or transparent backdrop, with rounded corners, a shadow, and a watermark if you like. Settings shows a live preview.',
    'beautify.macosWindow': 'macOS Window',
    'beautify.gradientOnly': 'Gradient Only',
    'beautify.backdrop': 'Backdrop:',

    'shortcuts.eyebrow': 'Shortcuts',
    'shortcuts.title': 'Most actions take one key',
    'shortcuts.desc': 'Change the global hotkeys in Settings. Press ? while capturing to see every key.',
    'shortcuts.note':
      'The defaults use ⌃⇧ from 1.0.7. Earlier versions used ⌥ and a letter, and updating keeps the hotkeys you have.',
    'shortcuts.tabGlobal': 'Global',
    'shortcuts.tabOverlay': 'While capturing',
    'shortcuts.tabPin': 'Pins',

    'sc.area': 'Capture',
    'sc.pin': 'Pin from clipboard',
    'sc.ocr': 'Recognize text',
    'sc.record': 'Start / stop recording',
    'sc.hex': 'Copy color (#HEX / HEX / rgb)',
    'sc.multi': 'Pick several windows',
    'sc.select': 'Select / delete annotation',
    'sc.shapes': 'Rectangle / ellipse / arrow / pen',
    'sc.tools': 'Mosaic / highlight / text / number',
    'sc.redact': 'Redact automatically',
    'sc.width': 'Width / text size',
    'sc.wheel': 'Scroll',
    'sc.undo': 'Undo / redo',
    'sc.export': 'Copy / save / pin / cancel',
    'sc.saveAs': 'Save As',
    'sc.modes': 'Scrolling capture / record / recognize text',
    'sc.help': 'Show every key',
    'sc.zoom': 'Zoom (25%–400%)',
    'sc.scrollKey': 'Scroll / trackpad',
    'sc.opacity': 'Opacity',
    'sc.scrollShort': 'Scroll',
    'sc.annotate': 'Annotate',
    'sc.compare': 'Compare mode / grid',
    'sc.nudge': 'Move 1 px / 10 px',
    'sc.arrows': 'Arrows',
    'sc.dragOut': 'Drag into another app',
    'sc.drag': 'Drag',
    'sc.reset': 'Actual size / copy',
    'sc.rightClick': 'Right-click',
    'sc.close': 'Close pin',
    'sc.dblClick': 'Double-click',

    'oss.eyebrow': 'Open Source & Privacy',
    'oss.title': 'Open code. Your data stays on your Mac.',
    'oss.desc':
      'Dual-licensed under MIT and Apache-2.0. No account, no subscription, no ads, and offline by default. Read every line of the source, or build it yourself.',
    'oss.localPill': 'Offline by default',
    'oss.c1.title': 'No telemetry, offline by default',
    'oss.c1.desc':
      'Captures, recordings, recognized text, and settings stay on your Mac. The only network request is an optional update check: off by default, and it sends only the app version.',
    'oss.c2.title': 'Only Apple’s own frameworks',
    'oss.c2.desc':
      'No Electron or other cross-platform runtime: just the system’s SwiftUI, AppKit, ScreenCaptureKit, CoreImage, Vision, and AVFoundation.',
    'oss.c3.title': 'Contributions welcome',
    'oss.c3.desc':
      'Issues, feature ideas, and pull requests are welcome. The dual license lets personal and commercial projects use and change myShot freely.',

    'faq.eyebrow': 'FAQ',
    'faq.title': 'Before you install',
    'faq.q1': 'Will macOS warn me when I open it?',
    'faq.a1': 'No. Releases are signed with an Apple Developer ID and notarized by Apple.',
    'faq.q2': 'Which permissions does it need?',
    'faq.a2':
      'Screen & System Audio Recording, for capturing and recording; reopen myShot after allowing it. Accessibility (auto-scroll), Input Monitoring (keystrokes in recordings), microphone, and camera are optional and only needed when you use them.',
    'faq.q3': 'Does it run on Intel Macs?',
    'faq.a3': 'Yes, with the Universal build. The Apple Silicon build is smaller. macOS 13 or later is required.',
    'faq.q4': 'Does it go online? Where is my data?',
    'faq.a4':
      'Not by default: no account, no analytics. History and settings live in ~/Library/Application Support/io.myshot.myShot/. The update check is optional, off by default, and sends only the app version.',
    'faq.q5': 'Can I change the hotkeys?',
    'faq.a5': 'Yes. In Settings → Hotkeys, click a hotkey and press the new combination. Press ? while capturing to see every key.',
    'faq.q6': 'How do I uninstall it?',
    'faq.a6':
      'Move myShot to the Trash. If you installed it with Homebrew, brew uninstall --zap --cask myshot also removes its settings and history.',

    'dl.eyebrow': 'Download',
    'dl.title': 'Get myShot for macOS',
    'dl.desc':
      'Requires macOS 13 or later. The Apple Silicon build is smaller; Intel Macs need the Universal build. Both are signed and notarized.',
    'dl.metaDefault': 'Apple Silicon and Universal builds from GitHub Releases',
    'dl.downloadArm64': 'Download for Apple Silicon',
    'dl.downloadUniversal': 'Universal (incl. Intel)',
    'dl.allReleases': 'All releases',
    'dl.brewTitle': 'Install with Homebrew',
    'dl.copy': 'Copy',
    'dl.copied': 'Copied ✓',
    'dl.permNote':
      'After the first launch, allow myShot in System Settings → Privacy & Security → Screen & System Audio Recording.',
    'dl.sourcePrefix': 'Building it yourself? See',
    'dl.sourceLink': 'Build from Source in the README',

    'footer.license': 'MIT / Apache-2.0 open source',
    'footer.privacy': 'Privacy',
    'footer.backTop': 'Back to top ↑',
  },
};

/* ==========================================================================
   1. Language Switcher (简 / 繁 / EN)
   ========================================================================== */
const SUPPORTED_LANGS = ['zh-CN', 'zh-TW', 'en'];
let currentLang = 'zh-CN';

/** Maps a browser or URL language tag to one of the site's languages, or null. */
function normalizeLang(tag) {
  const t = String(tag || '').toLowerCase();
  if (!t) return null;
  if (t === 'en' || t.startsWith('en-')) return 'en';
  if (!t.startsWith('zh')) return null;
  // Traditional: zh-TW, zh-HK, zh-MO, and any zh-Hant tag.
  if (/^zh-(hant|tw|hk|mo)\b/.test(t) || t.includes('-hant')) return 'zh-TW';
  return 'zh-CN';
}

function detectInitialLang() {
  const fromUrl = normalizeLang(new URLSearchParams(location.search).get('lang'));
  if (fromUrl) return fromUrl;
  let saved = null;
  try {
    saved = localStorage.getItem('myshot-lang');
  } catch {
    // Storage can be blocked; fall back to the browser's languages.
  }
  if (saved && I18N[saved]) return saved;
  const prefs = navigator.languages && navigator.languages.length ? navigator.languages : [navigator.language];
  for (const tag of prefs) {
    const lang = normalizeLang(tag);
    if (lang) return lang;
  }
  return 'en';
}

function applyLanguage(lang, { remember = false } = {}) {
  if (!I18N[lang]) return;
  currentLang = lang;
  if (remember) {
    try {
      localStorage.setItem('myshot-lang', lang);
    } catch {
      // Ignore: the choice just isn't remembered.
    }
    // Keep a shared link in the chosen language.
    const url = new URL(location.href);
    url.searchParams.set('lang', lang);
    history.replaceState(null, '', url);
  }
  const strings = I18N[lang];
  // A key missing in one language shows the Simplified Chinese text rather than nothing.
  const t = (key) => (strings[key] !== undefined ? strings[key] : I18N['zh-CN'][key]);

  document.documentElement.lang = lang === 'zh-TW' ? 'zh-Hant-TW' : lang === 'zh-CN' ? 'zh-Hans-CN' : 'en';
  document.title = t('meta.title');
  const description = document.querySelector('meta[name="description"]');
  if (description) description.setAttribute('content', t('meta.description'));

  document.querySelectorAll('[data-i18n]').forEach((el) => {
    const text = t(el.getAttribute('data-i18n'));
    if (text !== undefined) el.textContent = text;
  });

  document.querySelectorAll('[data-i18n-aria]').forEach((el) => {
    const text = t(el.getAttribute('data-i18n-aria'));
    if (text !== undefined) el.setAttribute('aria-label', text);
  });

  document.querySelectorAll('.lang-btn').forEach((btn) => {
    const active = btn.dataset.lang === lang;
    btn.classList.toggle('active', active);
    btn.setAttribute('aria-pressed', String(active));
  });
}

/* ==========================================================================
   2. GitHub Links & Dynamic Latest Release Integration
   ========================================================================== */
function initGitHubLinks() {
  const { githubOwner, githubRepo, fallbackVersion } = SITE_CONFIG;
  const repoUrl = `https://github.com/${githubOwner}/${githubRepo}`;
  const releasesUrl = `${repoUrl}/releases`;
  const latestUrl = `${repoUrl}/releases/latest`;
  const issuesUrl = `${repoUrl}/issues`;
  const sourceUrl = `${repoUrl}#build-from-source`;

  document.querySelectorAll('.js-github-repo').forEach((el) => {
    el.setAttribute('href', repoUrl);
  });
  document.querySelectorAll('.js-github-releases').forEach((el) => {
    el.setAttribute('href', releasesUrl);
  });
  document.querySelectorAll('.js-github-issues').forEach((el) => {
    el.setAttribute('href', issuesUrl);
  });
  document.querySelectorAll('.js-github-source').forEach((el) => {
    el.setAttribute('href', sourceUrl);
  });
  document.querySelectorAll('.js-latest-download').forEach((el) => {
    el.setAttribute('href', latestUrl);
  });
  document.querySelectorAll('.js-universal-download').forEach((el) => {
    el.setAttribute('href', latestUrl);
  });

  const buildCmd = document.getElementById('brew-cmd-code');
  if (buildCmd) {
    buildCmd.textContent = `brew tap ${githubOwner}/myshot ${repoUrl}\nbrew install --cask myshot`;
  }

  const navBadge = document.getElementById('nav-version-badge');
  if (navBadge) navBadge.textContent = fallbackVersion;

  // Skip live API fetch until the owner placeholder is configured
  if (githubOwner === 'YOUR_GITHUB_USERNAME') return;

  fetch(`https://api.github.com/repos/${githubOwner}/${githubRepo}/releases/latest`, {
    headers: { Accept: 'application/vnd.github+json' },
  })
    .then((res) => (res.ok ? res.json() : null))
    .then((release) => {
      if (!release || !release.tag_name) return;

      if (navBadge) navBadge.textContent = release.tag_name;
      const tagEl = document.getElementById('release-tag');
      if (tagEl) tagEl.textContent = release.tag_name;

      // Match Apple Silicon (arm64) and Universal assets (.dmg preferred over .zip)
      const assets = Array.isArray(release.assets) ? release.assets : [];
      const arm64Dmg = assets.find((a) => /arm64.*\.dmg$/i.test(a.name));
      const arm64Zip = assets.find((a) => /arm64.*\.zip$/i.test(a.name));
      const universalDmg = assets.find((a) => /universal.*\.dmg$/i.test(a.name));
      const universalZip = assets.find((a) => /universal.*\.zip$/i.test(a.name));
      const fallbackAsset =
        assets.find((a) => /\.dmg$/i.test(a.name)) ||
        assets.find((a) => /\.zip$/i.test(a.name));

      const primaryAsset = arm64Dmg || arm64Zip || universalDmg || fallbackAsset;
      const universalAsset = universalDmg || universalZip || fallbackAsset;

      if (primaryAsset && primaryAsset.browser_download_url) {
        document.querySelectorAll('.js-latest-download').forEach((el) => {
          el.setAttribute('href', primaryAsset.browser_download_url);
        });
      }
      if (universalAsset && universalAsset.browser_download_url) {
        document.querySelectorAll('.js-universal-download').forEach((el) => {
          el.setAttribute('href', universalAsset.browser_download_url);
        });
      }

      const metaParts = [];
      if (arm64Dmg || arm64Zip) {
        const a = arm64Dmg || arm64Zip;
        metaParts.push(`Apple Silicon ${(a.size / (1024 * 1024)).toFixed(1)} MB`);
      }
      if (universalDmg || universalZip) {
        const u = universalDmg || universalZip;
        metaParts.push(`Universal ${(u.size / (1024 * 1024)).toFixed(1)} MB`);
      } else if (primaryAsset && metaParts.length === 0) {
        metaParts.push(`${primaryAsset.name} · ${(primaryAsset.size / (1024 * 1024)).toFixed(1)} MB`);
      }

      const metaEl = document.getElementById('release-meta');
      if (metaEl && metaParts.length > 0) {
        metaEl.removeAttribute('data-i18n');
        metaEl.textContent = metaParts.join(' · ');
      }
    })
    .catch(() => {
      // Keep graceful fallback links on network error
    });
}

/* ==========================================================================
   3. Interactive Device Frame & Shortcut Tabs
   ========================================================================== */
function initInteractiveWidgets() {
  // Device frame tabs
  const frameEl = document.getElementById('device-frame');
  const frameBtns = document.querySelectorAll('.frame-chip');
  frameBtns.forEach((btn) => {
    btn.addEventListener('click', () => {
      const frame = btn.dataset.frame;
      frameBtns.forEach((b) => {
        const isCurrent = b === btn;
        b.classList.toggle('active', isCurrent);
        b.setAttribute('aria-selected', String(isCurrent));
      });
      if (frameEl) {
        frameEl.className = `device-frame frame-${frame}`;
      }
    });
  });

  // Backdrop gradient picker
  const canvasEl = document.getElementById('beautify-canvas');
  const gradBtns = document.querySelectorAll('.grad-dot');
  gradBtns.forEach((btn) => {
    btn.addEventListener('click', () => {
      const grad = btn.dataset.grad;
      gradBtns.forEach((b) => b.classList.toggle('active', b === btn));
      if (canvasEl) {
        canvasEl.classList.remove('grad-aurora', 'grad-sunset', 'grad-emerald', 'grad-obsidian');
        canvasEl.classList.add(`grad-${grad}`);
      }
    });
  });

  // Shortcut tabs
  const tabBtns = document.querySelectorAll('.tab-btn');
  const panels = document.querySelectorAll('.shortcut-grid');
  tabBtns.forEach((btn) => {
    btn.addEventListener('click', () => {
      const target = btn.dataset.tab;
      tabBtns.forEach((b) => {
        const isCurrent = b === btn;
        b.classList.toggle('active', isCurrent);
        b.setAttribute('aria-selected', String(isCurrent));
      });
      panels.forEach((panel) => {
        panel.classList.toggle('active', panel.dataset.panel === target);
      });
    });
  });

  // Copy build command
  const copyBtn = document.getElementById('copy-brew-cmd');
  const buildCode = document.getElementById('brew-cmd-code');
  if (copyBtn && buildCode && navigator.clipboard) {
    copyBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(buildCode.textContent || '');
        copyBtn.textContent = I18N[currentLang]['dl.copied'];
        copyBtn.removeAttribute('data-i18n');
        setTimeout(() => {
          copyBtn.textContent = I18N[currentLang]['dl.copy'];
          copyBtn.setAttribute('data-i18n', 'dl.copy');
        }, 1800);
      } catch {
        // Ignore clipboard errors in non-secure contexts
      }
    });
  }
}

/* ==========================================================================
   4. Fallback Parallax & Scroll Reveals (for browsers without CSS Scroll-Driven Animations)
   ========================================================================== */
function initScrollFallbacks() {
  const prefersMotion = matchMedia('(prefers-reduced-motion: no-preference)').matches;
  const supportsSDA = CSS.supports('(animation-timeline: view()) and (animation-range: entry)');
  if (!prefersMotion || supportsSDA) return;

  // Fallback for parallax layers using IntersectionObserver + passive scroll listener
  const narrowMedia = matchMedia('(max-width: 980px)');
  const wrappers = document.querySelectorAll('[data-parallax-wrapper]');
  wrappers.forEach((wrapper) => {
    const layers = wrapper.querySelectorAll('.parallax-layer');
    let rafId = 0;

    const updateParallax = () => {
      rafId = 0;
      if (narrowMedia.matches) {
        layers.forEach((layer) => {
          layer.style.transform = '';
        });
        return;
      }
      const rect = wrapper.getBoundingClientRect();
      const vh = window.innerHeight;
      const progress = Math.min(1, Math.max(0, (vh - rect.top) / (vh + rect.height)));
      layers.forEach((layer) => {
        const depth = parseFloat(layer.dataset.parallaxDepth || '0.15');
        const offset = (0.5 - progress) * depth * 220;
        layer.style.transform = `translate3d(0, ${offset.toFixed(1)}px, 0)`;
      });
    };

    const onScroll = () => {
      if (!rafId) rafId = requestAnimationFrame(updateParallax);
    };

    const observer = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            window.addEventListener('scroll', onScroll, { passive: true });
            updateParallax();
          } else {
            window.removeEventListener('scroll', onScroll);
          }
        });
      },
      { threshold: 0 }
    );
    observer.observe(wrapper);
  });

  // Fallback for scroll entry reveal
  const revealItems = document.querySelectorAll('.reveal-item');
  const revealObserver = new IntersectionObserver(
    (entries, obs) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add('js-reveal-visible');
          obs.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.12 }
  );

  revealItems.forEach((el) => {
    el.classList.add('js-reveal-pending');
    revealObserver.observe(el);
  });
}

/* ==========================================================================
   5. Responsive Navigation (Native Popover + Graceful Fallback)
   ========================================================================== */
function initResponsiveNav() {
  const header = document.querySelector('.site-header');
  const toggleBtn = document.getElementById('menu-toggle');
  const menu = document.getElementById('site-menu');
  if (!header || !toggleBtn || !menu) return;

  const supportsPopover = Object.hasOwn(HTMLElement.prototype, 'popover');
  const wideMedia = matchMedia('(min-width: 981px)');

  const setExpanded = (isOpen) => {
    toggleBtn.setAttribute('aria-expanded', String(isOpen));
    toggleBtn.classList.toggle('is-open', isOpen);
  };

  const closeMenu = () => {
    if (supportsPopover && menu.hasAttribute('popover')) {
      try {
        if (menu.matches(':popover-open')) menu.hidePopover();
      } catch {
        // Ignore if popover is not open
      }
    } else {
      menu.classList.remove(':popover-open');
    }
    setExpanded(false);
  };

  const syncLayout = () => {
    const isWide = wideMedia.matches;
    header.classList.toggle('is-wide', isWide);

    if (isWide) {
      closeMenu();
      menu.removeAttribute('popover');
    } else {
      menu.setAttribute('popover', 'auto');
    }
  };

  if (supportsPopover) {
    menu.addEventListener('toggle', (event) => {
      setExpanded(event.newState === 'open');
    });
  } else {
    // Lightweight fallback for older browsers without native Popover API
    toggleBtn.addEventListener('click', (event) => {
      event.stopPropagation();
      const willOpen = !menu.classList.contains(':popover-open');
      menu.classList.toggle(':popover-open', willOpen);
      setExpanded(willOpen);
    });

    document.addEventListener('click', (event) => {
      if (
        menu.classList.contains(':popover-open') &&
        !menu.contains(event.target) &&
        !toggleBtn.contains(event.target)
      ) {
        closeMenu();
      }
    });

    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && menu.classList.contains(':popover-open')) {
        closeMenu();
        toggleBtn.focus();
      }
    });
  }

  // Close mobile menu after selecting any navigation link
  menu.querySelectorAll('a').forEach((link) => {
    link.addEventListener('click', () => {
      if (!wideMedia.matches) closeMenu();
    });
  });

  syncLayout();
  if (typeof wideMedia.addEventListener === 'function') {
    wideMedia.addEventListener('change', syncLayout);
  } else {
    wideMedia.addListener(syncLayout);
  }
}

/* ==========================================================================
   Bootstrap
   ========================================================================== */
document.addEventListener('DOMContentLoaded', () => {
  applyLanguage(detectInitialLang());

  document.querySelectorAll('.lang-btn').forEach((btn) => {
    btn.addEventListener('click', () => applyLanguage(btn.dataset.lang, { remember: true }));
  });

  initResponsiveNav();
  initGitHubLinks();
  initInteractiveWidgets();
  initScrollFallbacks();
});
