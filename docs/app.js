/**
 * myShot Official Website Script
 * ============================================================
 * 配置说明：只需修改下方 SITE_CONFIG.githubOwner 为你的 GitHub 用户名，
 * 页面内所有 GitHub 链接、Homebrew 命令以及最新版 Release 下载按钮都会自动联动更新。
 */
const SITE_CONFIG = {
  githubOwner: 'xmllein',
  githubRepo: 'myShot',
  fallbackVersion: 'v1.0.3',
};

const I18N = {
  'zh-CN': {
    'meta.title': 'myShot — 快速、注重隐私的 macOS 截图与录屏工具',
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
      '按 ⌥A 开始截图：标注、打码、贴图、长截图、识别文字和录屏都在同一个浮层里完成。安装包约 1–3 MB，不需要账号，所有处理都在你的 Mac 上进行。',
    'hero.downloadBtn': '下载 macOS 版',
    'hero.githubBtn': '在 GitHub 查看源码',

    'metrics.size': '安装包体积',
    'metrics.network': '遥测与账号',
    'metrics.frames': '种设备外壳',
    'metrics.record': 'MP4 / MOV / GIF 录屏',

    'stage.ocrTitle': '离线识别文字',
    'stage.ocrBody': '在本机识别中英文，校对后一键复制。',
    'stage.pinTitle': '置顶贴图',
    'stage.opacity': '透明度',

    'features.eyebrow': '功能',
    'features.title': '截图前后要做的事，都在这里',
    'features.desc':
      '截图、标注、打码、贴图、长截图、录屏和文字识别，都用系统自带的框架在本机完成。',

    'feat.capture.title': '截图',
    'feat.capture.desc':
      '支持多显示器和 Retina。悬停自动吸附窗口，⇧ + 点击选多个窗口；可以截取上次区域、光标下的窗口，或延时截图。选区能按比例、常用尺寸或输入像素值精确调整。',
    'feat.capture.tag1': '延时截图',
    'feat.capture.tag2': '1:1 · 16:9 · 自定义尺寸',
    'feat.annotate.title': '标注与自动打码',
    'feat.annotate.desc':
      '矩形、椭圆、箭头、画笔、马赛克、高亮、文字（支持中文输入法）和序号，画完还能再改。按 I 自动模糊邮箱、手机号、Token、身份证号和银行卡号。',
    'feat.pin.title': '置顶贴图',
    'feat.pin.desc':
      '把截图钉在所有桌面和全屏应用之上，可缩放、调透明度、直接标注。对比模式（C）把设计稿半透明叠在页面上，配合网格（G）和 1px 微调做像素走查。',
    'feat.scroll.title': '长截图',
    'feat.scroll.desc': '手动滚动就能拼接，侧边实时预览。允许辅助功能权限后也可以自动滚动。',
    'feat.record.title': '录屏与 GIF',
    'feat.record.desc':
      'MP4、MOV、GIF，15/30/60 fps。可录系统声音和麦克风，支持摄像头画中画、按键和点击高亮。录完可以直接剪掉开头和结尾。',
    'feat.ocr.title': '识别文字和二维码',
    'feat.ocr.desc':
      '用 Apple Vision 在本机识别中英文，结果可以校对、合并换行后复制。截图时自动识别二维码和条形码，一键复制或打开链接。',
    'feat.picker.title': '取色与三种语言',
    'feat.picker.desc':
      '放大镜实时显示坐标和颜色，框选前按一个键复制 #HEX、HEX 或 rgb()。界面支持简体中文、繁體中文和 English，默认跟随系统。',
    'feat.history.title': '截图历史与自动化',
    'feat.history.desc':
      '按 ⌥H 打开截图历史：搜索、重新编辑标注或再次贴图，记录只保存在本机。也可以用 URL Scheme、快捷指令或 Raycast 触发截图。',
    'feat.history.tag': '快捷指令',

    'beautify.eyebrow': '带壳美化',
    'beautify.title': '给截图加上设备外壳和背景',
    'beautify.desc':
      '写更新日志、文档或发社交媒体时，把截图或剪贴板图片放进 MacBook、iMac、Studio Display、iPhone、iPad 或 macOS 窗口，配上渐变或透明背景。设置里能实时预览效果。',
    'beautify.macosWindow': 'macOS 窗口',
    'beautify.gradientOnly': '纯渐变卡片',
    'beautify.backdrop': '背景：',

    'shortcuts.eyebrow': '快捷键',
    'shortcuts.title': '大部分操作只需要一个键',
    'shortcuts.desc': '全局快捷键可以在设置中修改。截图时按 ? 随时查看全部按键。',
    'shortcuts.tabGlobal': '全局',
    'shortcuts.tabOverlay': '截图时',
    'shortcuts.tabPin': '贴图',

    'sc.area': '截图',
    'sc.last': '截取上次区域',
    'sc.cursor': '截取光标下窗口',
    'sc.pin': '从剪贴板贴图',
    'sc.delay': '延时截图',
    'sc.ocr': '截图识别文字',
    'sc.record': '开始 / 停止录屏',
    'sc.history': '截图历史',
    'sc.hex': '复制颜色（#HEX / HEX / rgb）',
    'sc.multi': '选择多个窗口',
    'sc.select': '选择 / 删除标注',
    'sc.shapes': '矩形 / 椭圆 / 箭头 / 画笔',
    'sc.tools': '马赛克 / 高亮 / 文字 / 序号',
    'sc.redact': '自动打码',
    'sc.undo': '撤销 / 重做',
    'sc.export': '复制 / 保存 / 贴图 / 退出',
    'sc.saveAs': '另存为',
    'sc.modes': '长截图 / 录屏 / 识别文字',
    'sc.zoom': '缩放（25%–400%）',
    'sc.scrollKey': '滚轮 / 双指',
    'sc.opacity': '透明度',
    'sc.scrollShort': '滚轮',
    'sc.annotate': '直接标注',
    'sc.compare': '对比模式 / 网格',
    'sc.nudge': '移动 1px / 10px',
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
      '截图和录屏需要「录屏与系统录音」权限，允许后重新打开 myShot。辅助功能（长截图自动滚动、按键高亮）、麦克风和摄像头都是可选的，只在用到时才需要。',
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
    'footer.backTop': '返回顶部 ↑',
  },

  en: {
    'meta.title': 'myShot — Fast, private screenshots and screen recording for macOS',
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
      'Press ⌥A to start: annotate, redact, pin, scroll-capture, read text, or record, all from one overlay. About 1–3 MB, no account, and everything runs on your Mac.',
    'hero.downloadBtn': 'Download for macOS',
    'hero.githubBtn': 'View on GitHub',

    'metrics.size': 'Download size',
    'metrics.network': 'Telemetry & accounts',
    'metrics.frames': 'Device frames',
    'metrics.record': 'MP4, MOV & GIF recording',

    'stage.ocrTitle': 'Offline text recognition',
    'stage.ocrBody': 'Reads Chinese and English on your Mac. Check it, then copy.',
    'stage.pinTitle': 'Pinned capture',
    'stage.opacity': 'Opacity',

    'features.eyebrow': 'Features',
    'features.title': 'Everything around a screenshot, in one app',
    'features.desc':
      'Capture, annotate, redact, pin, scroll-capture, record, and read text, all on your Mac with Apple’s built-in frameworks.',

    'feat.capture.title': 'Capture',
    'feat.capture.desc':
      'Works across displays at Retina resolution. Hover to snap to a window, ⇧-click to pick several, repeat the last area, capture the window under the cursor, or use a timer. Set the selection to a ratio, a common size, or exact pixels.',
    'feat.capture.tag1': 'Timer',
    'feat.capture.tag2': '1:1 · 16:9 · Custom size',
    'feat.annotate.title': 'Annotate and redact',
    'feat.annotate.desc':
      'Rectangles, ellipses, arrows, pen, mosaic, highlights, text (with input methods), and step numbers, all editable after drawing. Press I to blur emails, phone numbers, tokens, and ID and card numbers.',
    'feat.pin.title': 'Pins',
    'feat.pin.desc':
      'Keep a capture above every Space and full-screen app. Zoom it, fade it, annotate it. Compare mode (C) lays a design over the page, with a grid (G) and 1 px nudging for pixel checks.',
    'feat.scroll.title': 'Scrolling capture',
    'feat.scroll.desc':
      'Scroll by hand and watch the stitched image grow in a side preview. With Accessibility allowed, myShot can scroll for you.',
    'feat.record.title': 'Recording and GIF',
    'feat.record.desc':
      'MP4, MOV, or GIF at 15/30/60 fps, with system audio, microphone, camera picture-in-picture, and keystroke and click highlights. Trim the start and end right after recording.',
    'feat.ocr.title': 'Text and QR codes',
    'feat.ocr.desc':
      'Apple Vision reads Chinese and English on your Mac; correct the result, join lines, and copy. QR codes and barcodes are found while you capture, ready to copy or open.',
    'feat.picker.title': 'Color picker and three languages',
    'feat.picker.desc':
      'The magnifier shows the position and color under the cursor; one key copies #HEX, HEX, or rgb(). The interface comes in English, Simplified Chinese, and Traditional Chinese, following your system.',
    'feat.history.title': 'History and automation',
    'feat.history.desc':
      'Press ⌥H to search past captures, edit their annotations again, or pin them. History stays on your Mac. Start captures from URL schemes, Shortcuts, or Raycast.',
    'feat.history.tag': 'Shortcuts app',

    'beautify.eyebrow': 'Frames',
    'beautify.title': 'Put your screenshot in a device frame',
    'beautify.desc':
      'For release notes, docs, or posts: place a capture or clipboard image in a MacBook, iMac, Studio Display, iPhone, iPad, or macOS window, on a gradient or transparent backdrop. Settings shows a live preview.',
    'beautify.macosWindow': 'macOS Window',
    'beautify.gradientOnly': 'Gradient Only',
    'beautify.backdrop': 'Backdrop:',

    'shortcuts.eyebrow': 'Shortcuts',
    'shortcuts.title': 'Most actions take one key',
    'shortcuts.desc': 'Change the global hotkeys in Settings. Press ? while capturing to see every key.',
    'shortcuts.tabGlobal': 'Global',
    'shortcuts.tabOverlay': 'While capturing',
    'shortcuts.tabPin': 'Pins',

    'sc.area': 'Capture',
    'sc.last': 'Capture last area',
    'sc.cursor': 'Capture window under cursor',
    'sc.pin': 'Pin from clipboard',
    'sc.delay': 'Capture with timer',
    'sc.ocr': 'Capture text (OCR)',
    'sc.record': 'Start / stop recording',
    'sc.history': 'Capture history',
    'sc.hex': 'Copy color (#HEX / HEX / rgb)',
    'sc.multi': 'Pick several windows',
    'sc.select': 'Select / delete annotation',
    'sc.shapes': 'Rectangle / ellipse / arrow / pen',
    'sc.tools': 'Mosaic / highlight / text / number',
    'sc.redact': 'Redact automatically',
    'sc.undo': 'Undo / redo',
    'sc.export': 'Copy / save / pin / quit',
    'sc.saveAs': 'Save As',
    'sc.modes': 'Scrolling capture / record / OCR',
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
      'Screen & System Audio Recording, for capturing and recording; reopen myShot after allowing it. Accessibility (auto-scroll, keystroke highlights), microphone, and camera are optional and only needed when you use them.',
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
    'footer.backTop': 'Back to top ↑',
  },
};

/* ==========================================================================
   1. Language Switcher (ZH / EN)
   ========================================================================== */
let currentLang = 'zh-CN';

function detectInitialLang() {
  const saved = localStorage.getItem('myshot-lang');
  if (saved && I18N[saved]) return saved;
  const navLang = (navigator.language || '').toLowerCase();
  return navLang.startsWith('zh') ? 'zh-CN' : 'en';
}

function applyLanguage(lang) {
  if (!I18N[lang]) return;
  currentLang = lang;
  localStorage.setItem('myshot-lang', lang);
  document.documentElement.lang = lang;
  document.title = I18N[lang]['meta.title'];

  document.querySelectorAll('[data-i18n]').forEach((el) => {
    const key = el.getAttribute('data-i18n');
    const text = I18N[lang][key];
    if (text !== undefined) {
      el.textContent = text;
    }
  });

  document.querySelectorAll('[data-i18n-aria]').forEach((el) => {
    const key = el.getAttribute('data-i18n-aria');
    const text = I18N[lang][key];
    if (text !== undefined) {
      el.setAttribute('aria-label', text);
    }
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
    btn.addEventListener('click', () => applyLanguage(btn.dataset.lang));
  });

  initResponsiveNav();
  initGitHubLinks();
  initInteractiveWidgets();
  initScrollFallbacks();
});
