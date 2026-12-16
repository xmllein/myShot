/**
 * myShot Official Website Script
 * ============================================================
 * 配置说明：只需修改下方 SITE_CONFIG.githubOwner 为你的 GitHub 用户名，
 * 页面内所有 GitHub 链接、克隆命令以及最新版 Release 下载按钮都会自动联动更新。
 */
const SITE_CONFIG = {
  githubOwner: 'xmllein',
  githubRepo: 'myShot',
  fallbackVersion: 'v1.0.3',
};

const I18N = {
  'zh-CN': {
    'meta.title': 'myShot — 原生、极速、本地优先的 macOS 截图与录屏工具',
    'nav.features': '核心功能',
    'nav.beautify': '带壳美化',
    'nav.shortcuts': '快捷键流',
    'nav.opensource': '开源与隐私',
    'nav.download': '下载',
    'nav.getApp': '免费下载',
    'nav.menu': '菜单',
    'nav.menuAria': '打开导航菜单',

    'hero.pill': '100% 原生 Swift 构建 · macOS 13+ · MIT / Apache-2.0 双协议开源',
    'hero.titleLine1': '为 macOS 而生的',
    'hero.titleLine2': '极速原生截图与录屏套件',
    'hero.subtitle':
      '零 Electron 冗余，Release 体积仅 1–3 MB。集多屏 Retina 截图、矢量标注、GPU 马赛克、10 款设备带壳美化、置顶贴图、滚动长截图、离线 OCR 与区域录屏于一身——全部在你的 Mac 本地离线完成。',
    'hero.downloadBtn': '下载 macOS 版本',
    'hero.githubBtn': '查看 GitHub 源码',

    'metrics.size': '原生 Release 体积',
    'metrics.network': '网络请求与遥测',
    'metrics.frames': '高清矢量设备外壳',
    'metrics.record': '硬件加速 MP4 / GIF',

    'stage.ocrTitle': 'Apple Vision 离线 OCR',
    'stage.ocrBody': '中英文高精度本地识字，支持可逆合并换行与一键复制。',
    'stage.pinTitle': '置顶悬浮贴图',
    'stage.opacity': '透明度',

    'features.eyebrow': '核心能力',
    'features.title': '一个原生应用，覆盖全部视觉工作流',
    'features.desc':
      '深度调用 ScreenCaptureKit、CoreImage、Vision 与 AVFoundation，每个交互都为速度与 Retina 清晰度打磨。',

    'feat.capture.title': '多显示器 Retina 并发截图',
    'feat.capture.desc':
      '基于 ScreenCaptureKit 并发捕获所有外接显示器，完整保留各屏独立 DPI 缩放。支持悬停自动吸附窗口、⇧+点击多窗口组合、复现上次选区与延时倒计时 HUD。',
    'feat.capture.tag': '倒计时 HUD',
    'feat.annotate.title': '矢量标注与本地智能打码',
    'feat.annotate.desc':
      '矩形、椭圆、箭头、画笔、GPU CoreImage 马赛克、高亮、原生中文输入法文字与序号；支持二次选中编辑与一键智能打码（I）自动模糊邮箱、手机号与 Token。',
    'feat.pin.title': '置顶贴图与像素走查',
    'feat.pin.desc':
      '无边框 NSPanel 跨桌面/全屏置顶；支持直接矢量标注（A）、半透明 UI 对比模式（C）、16px 对齐网格（G）、1px 微调、鼠标穿透与 25%–400% 缩放。',
    'feat.scroll.title': '滚动长截图',
    'feat.scroll.desc':
      '实时纵向重叠检测拼接引擎与侧边实时预览条。无需权限即可手动滑动拼接，也支持开启辅助功能后的自动滚轮。',
    'feat.record.title': '进阶录屏与 GIF',
    'feat.record.desc':
      '先设置后录制：支持 MP4 / MOV / GIF、15/30/60 fps、麦克风 + 系统内音双轨混音、摄像头画中画（PiP）与按键/鼠标点击高亮提示。',
    'feat.ocr.title': '离线 OCR 与二维码识别',
    'feat.ocr.desc':
      'Apple Vision 本地高精度中英文识字（可编辑校对窗、可逆合并换行），并在截图浮层内自动识别二维码 / 条形码，一键复制或打开链接。',
    'feat.picker.title': '像素放大镜、精准取色与三语界面',
    'feat.picker.desc':
      '十字准星配合像素级放大镜实时读取坐标、RGB 与 HEX；未框选时单键复制 #HEX、纯 HEX 或 rgb(...)。界面支持简体中文、繁體中文与 English，可跟随系统或随时切换，偏好设置内附快速上手指南。',

    'beautify.eyebrow': '一键出图',
    'beautify.title': '10 款高清矢量设备外壳，秒变产品级展示图',
    'beautify.desc':
      '无论是写更新日志、技术博客还是社交媒体分享，截图或剪贴板图片均可一键套入 MacBook、iMac、Studio Display、iPhone 16 Pro 或 iPad Pro 矢量机身，搭配精选渐变或透明 PNG 导出。',
    'beautify.macosWindow': 'macOS 窗口',
    'beautify.gradientOnly': '纯渐变卡片',
    'beautify.backdrop': '背景风格：',

    'shortcuts.eyebrow': '纯键盘高效流',
    'shortcuts.title': '手不离键盘，毫秒级完成截图标注',
    'shortcuts.desc':
      '从全局唤起、像素取色、矢量标注到贴图与录屏，每个动作都有清晰直觉的快捷键，并支持在偏好设置中自由定制。',
    'shortcuts.tabGlobal': '全局快捷键',
    'shortcuts.tabOverlay': '截图浮层内',
    'shortcuts.tabPin': '悬浮贴图交互',

    'sc.area': '区域 / 窗口截图',
    'sc.last': '截取上次区域',
    'sc.cursor': '截取光标下窗口',
    'sc.pin': '从剪贴板贴图',
    'sc.delay': '延时倒计时截图',
    'sc.ocr': '离线 OCR 文字识别',
    'sc.record': '屏幕录制 / GIF（开始 / 停止）',
    'sc.hex': '复制 #HEX / 纯 HEX / rgb(...)',
    'sc.multi': '多窗口组合选区',
    'sc.shapes': '矩形 / 椭圆 / 箭头 / 画笔',
    'sc.tools': '马赛克 / 高亮 / 文字 / 序号',
    'sc.undo': '撤销 / 重做',
    'sc.export': '复制 / 保存 / 贴图 / 取消',
    'sc.modes': '滚动长截图 / 录屏 / OCR',
    'sc.zoom': '缩放尺寸（25%–400%）',
    'sc.scrollKey': '滚轮 / 双指',
    'sc.opacity': '调节窗口透明度',
    'sc.scrollShort': '滚轮',
    'sc.reset': '重置 1:1 / 复制图片',
    'sc.rightClick': '右键菜单',
    'sc.close': '关闭悬浮贴图',
    'sc.dblClick': '双击',

    'oss.eyebrow': '开源与隐私承诺',
    'oss.title': '代码完全透明，数据绝不离开你的 Mac',
    'oss.desc':
      'myShot 采用 MIT 与 Apache-2.0 双协议开源，无账号、无订阅、无广告，默认不联网。你可以直接审阅全部 Swift 源码，或自行编译签名。',
    'oss.localPill': '默认不联网',
    'oss.c1.title': '无遥测，默认不联网',
    'oss.c1.desc':
      '截图、录屏、OCR 与配置文件都只保存在本机。唯一的网络请求是可选的检查更新：默认关闭，只发送版本号。',
    'oss.c2.title': '纯原生 Apple 技术栈',
    'oss.c2.desc':
      '无第三方重型运行时依赖，仅链接系统内置 SwiftUI、AppKit、ScreenCaptureKit、CoreImage、Vision 与 AVFoundation。',
    'oss.c3.title': '欢迎社区共建',
    'oss.c3.desc':
      '欢迎提交 Issue、Feature Request 与 Pull Request。双协议授权允许个人与商业项目自由使用与二次开发。',

    'dl.eyebrow': '立即体验',
    'dl.title': '获取 myShot for macOS',
    'dl.desc':
      '需要 macOS 13.0+（推荐 macOS 14.0+ 以启用 SCScreenshotManager）。提供 Apple Silicon（M 系列芯片）专用轻量包与 Universal 通用安装包。',
    'dl.metaDefault': 'GitHub Releases 自动发布 Apple Silicon / Universal 安装包',
    'dl.downloadArm64': '下载 Apple Silicon 专用版',
    'dl.downloadUniversal': 'Universal 通用版 (Intel + M)',
    'dl.allReleases': '全部版本',
    'dl.buildTitle': '或从源码一键编译（Swift 5.10+）',
    'dl.copy': '复制命令',
    'dl.copied': '已复制 ✓',
    'dl.permNote': '首次运行请在「系统设置 → 隐私与安全性 → 录屏与系统录音」中授权 myShot。',

    'footer.license': 'MIT / Apache-2.0 开源项目',
    'footer.backTop': '返回顶部 ↑',
  },

  en: {
    'meta.title': 'myShot — Fast, Native, Local-First macOS Screenshot & Recorder',
    'nav.features': 'Features',
    'nav.beautify': 'Beautify',
    'nav.shortcuts': 'Shortcuts',
    'nav.opensource': 'Open Source',
    'nav.download': 'Download',
    'nav.getApp': 'Download',
    'nav.menu': 'Menu',
    'nav.menuAria': 'Toggle navigation menu',

    'hero.pill': '100% Native Swift · macOS 13+ · MIT / Apache-2.0 Dual-Licensed',
    'hero.titleLine1': 'Built purely for macOS.',
    'hero.titleLine2': 'Instant Screenshot, Pin & Recording.',
    'hero.subtitle':
      'Zero Electron bloat — a ~1–3 MB native Swift app combining multi-monitor Retina capture, vector annotations, GPU mosaic, 10 vector device frames, floating pins, scrolling capture, offline OCR, and screen recording.',
    'hero.downloadBtn': 'Download for macOS',
    'hero.githubBtn': 'View on GitHub',

    'metrics.size': 'Native Release Binary',
    'metrics.network': 'Network Calls & Telemetry',
    'metrics.frames': 'Vector Device Mockups',
    'metrics.record': 'Hardware MP4 / GIF',

    'stage.ocrTitle': 'Offline Apple Vision OCR',
    'stage.ocrBody': 'On-device English & Chinese text extraction with editable results and reversible line merging.',
    'stage.pinTitle': 'Floating Pin Window',
    'stage.opacity': 'Opacity',

    'features.eyebrow': 'Core Capabilities',
    'features.title': 'One native tool for your entire visual workflow',
    'features.desc':
      'Powered directly by ScreenCaptureKit, CoreImage, Vision, and AVFoundation — engineered for instant startup and crisp Retina clarity.',

    'feat.capture.title': 'Multi-Monitor Retina Capture',
    'feat.capture.desc':
      'Concurrent ScreenCaptureKit display capture preserving per-screen DPI. Features auto window snapping, ⇧+Click multi-window composition, last-area replay, and a countdown HUD.',
    'feat.capture.tag': 'Countdown HUD',
    'feat.annotate.title': 'Vector Annotations & Smart Redaction',
    'feat.annotate.desc':
      'Editable shapes, arrows, GPU CoreImage mosaic, highlights, CJK IME text, and step counters — plus 1-click Local Smart Auto-Redaction (I) for emails, phones, and API tokens.',
    'feat.pin.title': 'Floating Pins & UI Compare',
    'feat.pin.desc':
      'Borderless NSPanel pins float above all Spaces and full-screen apps with direct annotation (A), translucent UI Compare Mode (C), 16px grid (G), 1px nudging, and click-through.',
    'feat.scroll.title': 'Scrolling Long Capture',
    'feat.scroll.desc':
      'Live vertical overlap stitching engine with a real-time preview strip. Scroll manually with trackpad/wheel out of the box, or enable optional Auto-Scroll.',
    'feat.record.title': 'Pro Screen Recording & GIF',
    'feat.record.desc':
      'Configure before recording: MP4, MOV, or GIF at 15/30/60 fps with Mic + System Audio dual-track mixing, Camera PiP webcam overlay, and keystroke & mouse click highlights.',
    'feat.ocr.title': 'Offline OCR & QR / Barcode',
    'feat.ocr.desc':
      'On-device Apple Vision Chinese & English OCR with editable results, plus instant QR / barcode scanning in the capture overlay with 1-click copy or URL launch.',
    'feat.picker.title': 'Pixel Loupe, Color Picker & Three Languages',
    'feat.picker.desc':
      'Precision crosshair and zoomed loupe display live coordinates, RGB, and HEX; copy #HEX, raw HEX, or rgb(...) with a single key. Interface in English, Simplified Chinese, and Traditional Chinese, following your system or switched anytime, with a Quick Start guide in Preferences.',

    'beautify.eyebrow': 'One-Click Showcase',
    'beautify.title': '10 vector device frames for studio-grade mockups',
    'beautify.desc':
      'Wrap any screenshot or clipboard image in crisp vector hardware frames — MacBook Air/Pro, iMac, Studio Display, iPhone 16 Pro, or iPad Pro — with curated gradients or transparent PNG export.',
    'beautify.macosWindow': 'macOS Window',
    'beautify.gradientOnly': 'Gradient Card',
    'beautify.backdrop': 'Backdrop:',

    'shortcuts.eyebrow': 'Keyboard-Driven Workflow',
    'shortcuts.title': 'Capture, annotate, and export without touching the menu',
    'shortcuts.desc':
      'Every capture mode, color format, annotation tool, and export action maps to clean, memorable shortcuts — fully customizable in Preferences.',
    'shortcuts.tabGlobal': 'Global Hotkeys',
    'shortcuts.tabOverlay': 'Capture Overlay',
    'shortcuts.tabPin': 'Floating Pins',

    'sc.area': 'Area / Window Capture',
    'sc.last': 'Capture Last Area',
    'sc.cursor': 'Capture Window Under Cursor',
    'sc.pin': 'Pin Image from Clipboard',
    'sc.delay': 'Delayed Countdown Capture',
    'sc.ocr': 'Offline OCR Text Recognition',
    'sc.record': 'Screen Recording / GIF (Start / Stop)',
    'sc.hex': 'Copy #HEX / raw HEX / rgb(...)',
    'sc.multi': 'Multi-Window Selection',
    'sc.shapes': 'Rect / Ellipse / Arrow / Freehand',
    'sc.tools': 'Mosaic / Highlight / Text / Counter',
    'sc.undo': 'Undo / Redo',
    'sc.export': 'Copy / Save / Pin / Cancel',
    'sc.modes': 'Scrolling Capture / Record / OCR',
    'sc.zoom': 'Zoom (25%–400%)',
    'sc.scrollKey': 'Scroll / Trackpad',
    'sc.opacity': 'Adjust Window Opacity',
    'sc.scrollShort': 'Scroll',
    'sc.reset': 'Reset 1:1 / Copy Image',
    'sc.rightClick': 'Right-Click Menu',
    'sc.close': 'Close Pin Window',
    'sc.dblClick': 'Double-Click',

    'oss.eyebrow': 'Open Source & Privacy',
    'oss.title': '100% transparent code. Nothing leaves your Mac.',
    'oss.desc':
      'Dual-licensed under MIT and Apache-2.0. No accounts, no subscriptions, no ads, and offline by default. Inspect every line of Swift or build and sign it yourself.',
    'oss.localPill': 'Offline by Default',
    'oss.c1.title': 'No Telemetry, Offline by Default',
    'oss.c1.desc':
      'Screenshots, recordings, OCR results, and settings stay on your Mac. The only network request is an optional update check: off by default, and it sends only the app version.',
    'oss.c2.title': 'Pure Native Apple Stack',
    'oss.c2.desc':
      'No heavy cross-platform runtimes — links only native SwiftUI, AppKit, ScreenCaptureKit, CoreImage, Vision, and AVFoundation.',
    'oss.c3.title': 'Community Welcome',
    'oss.c3.desc':
      'Issues, feature ideas, and pull requests are welcome. Permissive dual licensing lets you use or extend myShot freely.',

    'dl.eyebrow': 'Get Started',
    'dl.title': 'Download myShot for macOS',
    'dl.desc':
      'Requires macOS 13.0+ (macOS 14.0+ recommended for SCScreenshotManager). Ships with a dedicated Apple Silicon (arm64) build and a Universal macOS package.',
    'dl.metaDefault': 'Automated Apple Silicon & Universal DMG / ZIP builds via GitHub Releases',
    'dl.downloadArm64': 'Download for Apple Silicon',
    'dl.downloadUniversal': 'Universal (Intel + M)',
    'dl.allReleases': 'All Releases',
    'dl.buildTitle': 'Or build from source (Swift 5.10+)',
    'dl.copy': 'Copy',
    'dl.copied': 'Copied ✓',
    'dl.permNote':
      'On first launch, grant Screen & System Audio Recording permission in System Settings → Privacy & Security.',

    'footer.license': 'MIT / Apache-2.0 Open Source',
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

  document.querySelectorAll('.js-github-repo').forEach((el) => {
    el.setAttribute('href', repoUrl);
  });
  document.querySelectorAll('.js-github-releases').forEach((el) => {
    el.setAttribute('href', releasesUrl);
  });
  document.querySelectorAll('.js-github-issues').forEach((el) => {
    el.setAttribute('href', issuesUrl);
  });
  document.querySelectorAll('.js-latest-download').forEach((el) => {
    el.setAttribute('href', latestUrl);
  });
  document.querySelectorAll('.js-universal-download').forEach((el) => {
    el.setAttribute('href', latestUrl);
  });

  const buildCmd = document.getElementById('build-cmd-code');
  if (buildCmd) {
    buildCmd.textContent = `git clone ${repoUrl}.git\ncd ${githubRepo}\nMYSHOT_BUILD_CONFIG=release ./scripts/dev-app.sh`;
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
  const copyBtn = document.getElementById('copy-build-cmd');
  const buildCode = document.getElementById('build-cmd-code');
  if (copyBtn && buildCode && navigator.clipboard) {
    copyBtn.addEventListener('click', async () => {
      try {
        await navigator.clipboard.writeText(buildCode.textContent || '');
        copyBtn.textContent = I18N[currentLang]['dl.copied'];
        setTimeout(() => {
          copyBtn.textContent = I18N[currentLang]['dl.copy'];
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
