#!/usr/bin/env python3
"""
Generate Mac App Store 2560x1600 Retina showcase screenshots (zh-Hans & en)
using headless Google Chrome + real myShot assets.

Output:
  dist-mas/screenshots/zh-Hans/01-*.png .. 04-*.png
  dist-mas/screenshots/en/01-*.png .. 04-*.png
"""

from __future__ import annotations

import base64
import html
import os
import subprocess
import tempfile
from pathlib import Path

CHROME_BIN = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def data_uri(path: Path) -> str:
    raw = path.read_bytes()
    b64 = base64.b64encode(raw).decode("ascii")
    return f"data:image/png;base64,{b64}"


def render_html_to_png(html_content: str, out_png: Path) -> None:
    out_png.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False, encoding="utf-8") as tmp:
        tmp.write(html_content)
        tmp_path = Path(tmp.name)
    try:
        subprocess.run(
            [
                CHROME_BIN,
                "--headless=new",
                "--disable-gpu",
                "--hide-scrollbars",
                "--force-device-scale-factor=2",
                "--window-size=1280,800",
                f"--screenshot={out_png}",
                tmp_path.as_uri(),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    finally:
        tmp_path.unlink(missing_ok=True)


def base_page(title: str, subtitle: str, badge: str, icon_uri: str, gradient: str, body_html: str) -> str:
    return f"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8" />
<style>
  * {{ box-sizing: border-box; margin: 0; padding: 0; }}
  html, body {{
    width: 1280px;
    height: 800px;
    overflow: hidden;
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "PingFang SC", "Helvetica Neue", sans-serif;
    background: {gradient};
    color: #ffffff;
    -webkit-font-smoothing: antialiased;
  }}
  .canvas {{
    width: 1280px;
    height: 800px;
    padding: 44px 56px 40px;
    display: flex;
    flex-direction: column;
    position: relative;
  }}
  .glow {{
    position: absolute;
    width: 580px;
    height: 580px;
    border-radius: 50%;
    filter: blur(110px);
    opacity: 0.34;
    pointer-events: none;
  }}
  .glow-1 {{ top: -220px; right: -120px; background: #5ac8fa; }}
  .glow-2 {{ bottom: -240px; left: -100px; background: #bf5af2; }}
  .header {{
    display: flex;
    align-items: center;
    justify-content: space-between;
    z-index: 2;
    margin-bottom: 24px;
  }}
  .brand {{
    display: flex;
    align-items: center;
    gap: 14px;
  }}
  .brand img {{
    width: 44px;
    height: 44px;
    border-radius: 11px;
    box-shadow: 0 8px 24px rgba(0,0,0,0.35);
  }}
  .brand-name {{
    font-size: 20px;
    font-weight: 700;
    letter-spacing: -0.02em;
  }}
  .pill {{
    padding: 7px 14px;
    border-radius: 999px;
    background: rgba(255,255,255,0.12);
    border: 1px solid rgba(255,255,255,0.2);
    backdrop-filter: blur(16px);
    font-size: 13px;
    font-weight: 600;
    color: rgba(255,255,255,0.92);
  }}
  .hero-text {{
    z-index: 2;
    margin-bottom: 26px;
  }}
  .hero-text h1 {{
    font-size: 46px;
    font-weight: 750;
    letter-spacing: -0.03em;
    line-height: 1.12;
    margin-bottom: 10px;
  }}
  .hero-text p {{
    font-size: 20px;
    color: rgba(255,255,255,0.80);
    font-weight: 450;
  }}
  .stage {{
    flex: 1;
    z-index: 2;
    display: flex;
    align-items: center;
    justify-content: center;
    min-height: 0;
  }}
  .window {{
    background: rgba(20, 23, 33, 0.86);
    border: 1px solid rgba(255,255,255,0.16);
    border-radius: 18px;
    box-shadow: 0 28px 70px rgba(0,0,0,0.48), inset 0 1px 0 rgba(255,255,255,0.14);
    overflow: hidden;
  }}
  .titlebar {{
    height: 34px;
    padding: 0 14px;
    display: flex;
    align-items: center;
    gap: 8px;
    background: rgba(255,255,255,0.05);
    border-bottom: 1px solid rgba(255,255,255,0.08);
    font-size: 12px;
    color: rgba(255,255,255,0.65);
  }}
  .dot {{ width: 11px; height: 11px; border-radius: 50%; }}
  .dot.r {{ background: #ff5f57; }}
  .dot.y {{ background: #febc2e; }}
  .dot.g {{ background: #28c840; }}
  .card-grid {{
    display: grid;
    gap: 20px;
    width: 100%;
    height: 100%;
  }}
  .glass-card {{
    background: rgba(18, 21, 31, 0.72);
    border: 1px solid rgba(255,255,255,0.15);
    border-radius: 20px;
    padding: 26px;
    box-shadow: 0 24px 60px rgba(0,0,0,0.38);
    display: flex;
    flex-direction: column;
    justify-content: space-between;
  }}
  .tag-row {{
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
  }}
  .chip {{
    padding: 7px 13px;
    border-radius: 10px;
    background: rgba(255,255,255,0.10);
    border: 1px solid rgba(255,255,255,0.14);
    font-size: 14px;
    font-weight: 550;
    color: rgba(255,255,255,0.92);
  }}
  .chip.accent {{
    background: rgba(10, 132, 255, 0.25);
    border-color: rgba(10, 132, 255, 0.55);
    color: #9ed0ff;
  }}
  .chip.green {{
    background: rgba(48, 209, 88, 0.20);
    border-color: rgba(48, 209, 88, 0.45);
    color: #8df0a8;
  }}
</style>
</head>
<body>
  <div class="canvas">
    <div class="glow glow-1"></div>
    <div class="glow glow-2"></div>
    <div class="header">
      <div class="brand">
        <img src="{icon_uri}" alt="myShot" />
        <span class="brand-name">myShot</span>
      </div>
      <div class="pill">{html.escape(badge)}</div>
    </div>
    <div class="hero-text">
      <h1>{html.escape(title)}</h1>
      <p>{html.escape(subtitle)}</p>
    </div>
    <div class="stage">
      {body_html}
    </div>
  </div>
</body>
</html>
"""


def build_slides(root: Path, lang: str) -> list[tuple[str, str]]:
    icon_uri = data_uri(root / "assets/macos/AppIcon.png")
    guide_file = "assets/toolbar-guide-zh.png" if lang == "zh-Hans" else "assets/toolbar-guide-en.png"
    guide_uri = data_uri(root / guide_file)
    is_zh = lang == "zh-Hans"

    # Slide 1: Real toolbar & annotation screenshot
    s1_body = f"""
      <div class="window" style="width: 1060px; height: 530px; display:flex; flex-direction:column;">
        <div class="titlebar">
          <span class="dot r"></span><span class="dot y"></span><span class="dot g"></span>
          <span style="margin-left:8px;">myShot — {"选区标注与快捷工具栏" if is_zh else "Selection & Annotation Toolbar"}</span>
        </div>
        <div style="flex:1; background:#0d1017; display:flex; align-items:center; justify-content:center; padding:12px;">
          <img src="{guide_uri}" style="max-width:100%; max-height:100%; border-radius:10px; object-fit:contain;" />
        </div>
      </div>
    """
    slide1 = base_page(
        title="精准截图与丰富标注，一步到位" if is_zh else "Capture, Annotate & Redact in One Flow",
        subtitle="窗口吸附、矩形/箭头/步骤序号、智能打码与像素级取色放大镜" if is_zh else "Smart window snapping, shapes, arrows, step numbers, smart redaction, and pixel loupe",
        badge="macOS 原生 · Swift & ScreenCaptureKit" if is_zh else "Native macOS · Swift & ScreenCaptureKit",
        icon_uri=icon_uri,
        gradient="linear-gradient(135deg, #0b1020 0%, #162447 52%, #1b1b3a 100%)",
        body_html=s1_body,
    )

    # Slide 2: Pin + Offline OCR + QR
    s2_body = f"""
      <div class="card-grid" style="grid-template-columns: 1.08fr 1fr; height: 520px;">
        <div class="glass-card">
          <div>
            <div style="font-size:13px; text-transform:uppercase; letter-spacing:0.08em; color:#64d2ff; font-weight:700; margin-bottom:8px;">
              {"桌面置顶贴图" if is_zh else "ALWAYS-ON-TOP PINS"}
            </div>
            <div style="font-size:26px; font-weight:700; margin-bottom:14px;">
              {"把截图固定在屏幕上随时对照" if is_zh else "Pin references above every window"}
            </div>
            <div class="window" style="padding:18px; background:rgba(12,15,24,0.92);">
              <div style="display:flex; justify-content:space-between; align-items:center; margin-bottom:14px;">
                <span style="font-size:13px; color:#98a2b3;">{"置顶贴图 · 88% 不透明度 · 滚轮缩放" if is_zh else "Pinned Capture · 88% Opacity · Scroll to Zoom"}</span>
                <span class="chip accent" style="padding:4px 10px; font-size:12px;">⌥T</span>
              </div>
              <div style="height:175px; border-radius:12px; background:linear-gradient(135deg,#1d2b53,#2e4c7d); border:1px solid rgba(255,255,255,0.14); padding:18px; display:flex; flex-direction:column; justify-content:space-between;">
                <div style="font-family:ui-monospace,SFMono-Regular,monospace; font-size:14px; color:#d0e7ff; line-height:1.6;">
                  <div>GET /api/v2/releases/latest</div>
                  <div style="color:#8df0a8;">HTTP/2 200 OK · 14 ms</div>
                  <div style="color:#ffd60a;">"version": "1.0.7"</div>
                </div>
                <div style="display:flex; gap:8px;">
                  <span class="chip" style="font-size:12px; padding:4px 9px;">{"缩放 125%" if is_zh else "Zoom 125%"}</span>
                  <span class="chip" style="font-size:12px; padding:4px 9px;">{"对比模式" if is_zh else "Compare"}</span>
                  <span class="chip" style="font-size:12px; padding:4px 9px;">{"双击关闭" if is_zh else "Double-Click Close"}</span>
                </div>
              </div>
            </div>
          </div>
          <div class="tag-row">
            <span class="chip">{"从剪贴板贴图" if is_zh else "Pin from Clipboard"}</span>
            <span class="chip">{"重新打开关闭的贴图" if is_zh else "Reopen Closed Pin"}</span>
          </div>
        </div>

        <div class="glass-card">
          <div>
            <div style="font-size:13px; text-transform:uppercase; letter-spacing:0.08em; color:#30d158; font-weight:700; margin-bottom:8px;">
              {"Apple Vision 离线识别" if is_zh else "ON-DEVICE APPLE VISION"}
            </div>
            <div style="font-size:26px; font-weight:700; margin-bottom:14px;">
              {"离线文字识别与二维码扫码" if is_zh else "Offline OCR & QR Detection"}
            </div>
            <div class="window" style="padding:18px; background:rgba(12,15,24,0.92);">
              <div style="font-size:14px; color:#e5e7eb; line-height:1.75; margin-bottom:14px;">
                {"「框选图片、网页或 PDF 中的任意文字，基于 macOS Vision 框架本地识别中英文，一键复制，无需上传云端。」" if is_zh else "“Select text inside any image, video frame, or PDF. Apple Vision extracts bilingual text locally in milliseconds — nothing ever leaves your Mac.”"}
              </div>
              <div style="display:flex; align-items:center; justify-content:space-between; padding-top:12px; border-top:1px solid rgba(255,255,255,0.1);">
                <span class="chip green" style="font-size:12px; padding:5px 10px;">{"✓ 100% 本地离线" if is_zh else "✓ 100% On-Device"}</span>
                <span class="chip accent" style="font-size:12px; padding:5px 10px;">{"一键复制全部" if is_zh else "Copy All Text"}</span>
              </div>
            </div>
          </div>
          <div class="tag-row">
            <span class="chip">{"自动识别二维码 / 条形码" if is_zh else "Auto QR & Barcodes"}</span>
            <span class="chip">{"智能识别并打码隐私信息" if is_zh else "Smart Redact"}</span>
          </div>
        </div>
      </div>
    """
    slide2 = base_page(
        title="桌面置顶贴图 & 本地离线 OCR" if is_zh else "Floating Pins & Offline OCR",
        subtitle="贴在屏幕上多图对照，或是秒速提取画面里的文字与二维码" if is_zh else "Keep references floating while you work, and extract text or QR codes completely offline",
        badge="Vision 本地引擎 · 零云端上传" if is_zh else "Apple Vision · Zero Cloud Uploads",
        icon_uri=icon_uri,
        gradient="linear-gradient(135deg, #0d1624 0%, #102a43 52%, #1d1438 100%)",
        body_html=s2_body,
    )

    # Slide 3: Device frames + Scrolling Capture
    s3_body = f"""
      <div class="card-grid" style="grid-template-columns: 1.25fr 0.95fr; height: 520px;">
        <div class="glass-card" style="background:linear-gradient(135deg, rgba(88,86,214,0.35), rgba(10,132,255,0.28));">
          <div>
            <div style="font-size:13px; text-transform:uppercase; letter-spacing:0.08em; color:#d8b4fe; font-weight:700; margin-bottom:8px;">
              {"精装加壳与渐变背景" if is_zh else "BEAUTIFY & DEVICE MOCKUPS"}
            </div>
            <div style="font-size:26px; font-weight:700; margin-bottom:16px;">
              {"一键为截图套上设备外壳与柔和阴影" if is_zh else "Presentation-ready shots in one click"}
            </div>
            <div style="border-radius:16px; padding:24px; background:linear-gradient(135deg,#667eea 0%,#764ba2 50%,#f093fb 100%); box-shadow:0 20px 50px rgba(0,0,0,0.35);">
              <div style="background:#0f1118; border-radius:14px; border:3px solid rgba(255,255,255,0.25); overflow:hidden; box-shadow:0 20px 45px rgba(0,0,0,0.45);">
                <div class="titlebar" style="height:28px;">
                  <span class="dot r"></span><span class="dot y"></span><span class="dot g"></span>
                  <span style="margin-left:6px; font-size:11px;">MacBook Pro 14" · Studio Display · iPhone · iPad</span>
                </div>
                <div style="height:150px; padding:18px; display:flex; align-items:center; justify-content:space-between; background:linear-gradient(135deg,#131926,#1b2436);">
                  <div>
                    <div style="font-size:18px; font-weight:700; margin-bottom:6px;">{"直接给剪贴板图片加壳" if is_zh else "Frame Clipboard Images"}</div>
                    <div style="font-size:13px; color:#98a2b3;">{"圆角 · 阴影 · 渐变背景 · 水印预设" if is_zh else "Rounded corners · Shadows · Gradients · Watermarks"}</div>
                  </div>
                  <img src="{icon_uri}" style="width:64px; height:64px; border-radius:16px;" />
                </div>
              </div>
            </div>
          </div>
          <div class="tag-row">
            <span class="chip">MacBook Pro</span>
            <span class="chip">Studio Display</span>
            <span class="chip">iPhone / iPad</span>
            <span class="chip">{"自定义水印" if is_zh else "Watermarks"}</span>
          </div>
        </div>

        <div class="glass-card">
          <div>
            <div style="font-size:13px; text-transform:uppercase; letter-spacing:0.08em; color:#ffd60a; font-weight:700; margin-bottom:8px;">
              {"实时长截图拼接" if is_zh else "SCROLLING CAPTURE"}
            </div>
            <div style="font-size:26px; font-weight:700; margin-bottom:14px;">
              {"滚动页面，自动无缝拼接长图" if is_zh else "Stitch long pages as you scroll"}
            </div>
            <div class="window" style="padding:16px; background:rgba(12,15,24,0.9);">
              <div style="display:flex; gap:14px; align-items:stretch; height:210px;">
                <div style="flex:1; display:flex; flex-direction:column; gap:10px;">
                  <div style="flex:1; border-radius:10px; background:rgba(255,255,255,0.07); padding:12px; font-size:13px; color:#cbd5e1;">
                    {"第 1 屏 · 顶部标题与导航" if is_zh else "Frame 1 · Header & Overview"}
                  </div>
                  <div style="flex:1; border-radius:10px; background:rgba(10,132,255,0.16); border:1px dashed rgba(10,132,255,0.6); padding:12px; font-size:13px; color:#9ed0ff;">
                    {"第 2 屏 · 智能特征对齐重叠区域" if is_zh else "Frame 2 · Overlap Auto-Aligned"}
                  </div>
                  <div style="flex:1; border-radius:10px; background:rgba(48,209,88,0.14); padding:12px; font-size:13px; color:#8df0a8;">
                    {"第 3 屏 · 实时预览拼接长图" if is_zh else "Frame 3 · Live Stitched Preview"}
                  </div>
                </div>
                <div style="width:68px; border-radius:10px; background:linear-gradient(180deg,#3b82f6,#8b5cf6,#10b981); opacity:0.85; display:flex; align-items:flex-end; justify-content:center; padding:8px; font-size:11px; font-weight:700;">
                  3840px
                </div>
              </div>
            </div>
          </div>
          <div class="tag-row">
            <span class="chip">{"实时右侧预览" if is_zh else "Live Strip Preview"}</span>
            <span class="chip">{"直接复制 / 保存 / OCR" if is_zh else "Copy / Save / OCR"}</span>
          </div>
        </div>
      </div>
    """
    slide3 = base_page(
        title="设备外壳美化 & 长截图实时拼接" if is_zh else "Device Mockups & Scrolling Capture",
        subtitle="把普通截图变成精致演示图，再长的网页和文档也能拼成一张高清长图" if is_zh else "Turn plain screenshots into polished visuals and stitch tall pages seamlessly",
        badge="高颜值分享 · 无需设计软件" if is_zh else "Share-Ready · Zero Design Tools Needed",
        icon_uri=icon_uri,
        gradient="linear-gradient(135deg, #160f29 0%, #241642 52%, #102542 100%)",
        body_html=s3_body,
    )

    # Slide 4: Screen Recording + App Sandbox Privacy
    s4_body = f"""
      <div class="card-grid" style="grid-template-columns: 1.15fr 0.95fr; height: 520px;">
        <div class="glass-card">
          <div>
            <div style="font-size:13px; text-transform:uppercase; letter-spacing:0.08em; color:#ff453a; font-weight:700; margin-bottom:8px;">
              {"高清录屏与快速剪辑" if is_zh else "SCREEN RECORDING & TRIMMING"}
            </div>
            <div style="font-size:26px; font-weight:700; margin-bottom:16px;">
              {"MP4 / MOV / GIF · 声音、画中画与点击高亮" if is_zh else "MP4, MOV & GIF with Audio & Camera PiP"}
            </div>
            <div class="window" style="padding:18px; background:rgba(12,15,24,0.92);">
              <div style="display:flex; align-items:center; justify-content:space-between; background:rgba(255,255,255,0.06); border:1px solid rgba(255,255,255,0.12); border-radius:12px; padding:12px 16px; margin-bottom:16px;">
                <div style="display:flex; align-items:center; gap:10px;">
                  <span style="width:12px; height:12px; border-radius:50%; background:#ff453a; box-shadow:0 0 12px #ff453a;"></span>
                  <span style="font-family:ui-monospace,SFMono-Regular,monospace; font-size:15px; font-weight:600;">00:42</span>
                  <span class="chip" style="font-size:12px; padding:3px 8px;">MP4 · 60 fps</span>
                </div>
                <div style="display:flex; gap:8px;">
                  <span class="chip accent" style="font-size:12px; padding:4px 9px;">{"系统音频" if is_zh else "System Audio"}</span>
                  <span class="chip accent" style="font-size:12px; padding:4px 9px;">{"麦克风" if is_zh else "Mic"}</span>
                  <span class="chip accent" style="font-size:12px; padding:4px 9px;">{"画中画" if is_zh else "Camera PiP"}</span>
                </div>
              </div>
              <div style="display:grid; grid-template-columns:1fr 1fr; gap:12px;">
                <div style="background:rgba(255,255,255,0.05); border-radius:12px; padding:14px;">
                  <div style="font-size:15px; font-weight:650; margin-bottom:4px;">{"点击波纹高亮" if is_zh else "Click Ripples"}</div>
                  <div style="font-size:13px; color:#98a2b3;">{"左右键点击视觉反馈，做教程更清晰" if is_zh else "Clear visual click cues for demos and tutorials"}</div>
                </div>
                <div style="background:rgba(255,255,255,0.05); border-radius:12px; padding:14px;">
                  <div style="font-size:15px; font-weight:650; margin-bottom:4px;">{"录完直接裁剪" if is_zh else "Built-in Trim"}</div>
                  <div style="font-size:13px; color:#98a2b3;">{"缩略图一键切掉片头片尾，原视频移至废纸篓" if is_zh else "Trim head and tail right after stopping"}</div>
                </div>
              </div>
            </div>
          </div>
          <div class="tag-row">
            <span class="chip">{"开始前倒计时" if is_zh else "Countdown"}</span>
            <span class="chip">{"暂停 / 继续" if is_zh else "Pause & Resume"}</span>
            <span class="chip">{"Retina 清晰度" if is_zh else "Retina Output"}</span>
          </div>
        </div>

        <div class="glass-card" style="background:linear-gradient(145deg, rgba(16,185,129,0.20), rgba(15,23,42,0.82));">
          <div>
            <div style="font-size:13px; text-transform:uppercase; letter-spacing:0.08em; color:#34d399; font-weight:700; margin-bottom:8px;">
              {"零网络 · 纯粹隐私" if is_zh else "PRIVACY BY DESIGN"}
            </div>
            <div style="font-size:26px; font-weight:700; margin-bottom:16px;">
              {"不需要账号，完全离线运行" if is_zh else "No Account. 100% Offline."}
            </div>
            <div style="display:flex; flex-direction:column; gap:12px;">
              <div style="background:rgba(0,0,0,0.28); border:1px solid rgba(52,211,153,0.28); border-radius:12px; padding:14px 16px;">
                <div style="font-size:15px; font-weight:650; color:#a7f3d0;">{"✓ 零网络权限" if is_zh else "✓ Zero Network Entitlement"}</div>
                <div style="font-size:13px; color:#cbd5e1; margin-top:3px;">{"Mac App Store 沙盒版不发起任何网络请求" if is_zh else "Sandboxed Mac App Store build makes zero network requests"}</div>
              </div>
              <div style="background:rgba(0,0,0,0.28); border:1px solid rgba(255,255,255,0.12); border-radius:12px; padding:14px 16px;">
                <div style="font-size:15px; font-weight:650;">{"✓ 数据只留在你的 Mac" if is_zh else "✓ Everything Stays on Your Mac"}</div>
                <div style="font-size:13px; color:#cbd5e1; margin-top:3px;">{"截图历史、偏好设置与录屏全部本地存储，随时清空" if is_zh else "History, settings, and exports stay local and can be cleared anytime"}</div>
              </div>
              <div style="background:rgba(0,0,0,0.28); border:1px solid rgba(255,255,255,0.12); border-radius:12px; padding:14px 16px;">
                <div style="font-size:15px; font-weight:650;">{"✓ 支持快捷指令与历史回溯" if is_zh else "✓ Shortcuts & Capture History"}</div>
                <div style="font-size:13px; color:#cbd5e1; margin-top:3px;">{"内置本地历史画廊、支持二次编辑标注与快捷指令触发" if is_zh else "Re-edit annotations from history or trigger via Apple Shortcuts"}</div>
              </div>
            </div>
          </div>
          <div class="tag-row">
            <span class="chip green">App Sandbox</span>
            <span class="chip green">{"无遥测无广告" if is_zh else "Zero Telemetry"}</span>
          </div>
        </div>
      </div>
    """
    slide4 = base_page(
        title="高清录屏剪辑 & 100% 本地隐私" if is_zh else "Screen Recording & 100% Local Privacy",
        subtitle="录制音画与摄像头画中画，完全离线运行在 macOS App Sandbox 中" if is_zh else "Record video, audio, and camera PiP — completely offline inside macOS App Sandbox",
        badge="无账号 · 无遥测 · 完全离线" if is_zh else "No Account · No Telemetry · Offline",
        icon_uri=icon_uri,
        gradient="linear-gradient(135deg, #091a1a 0%, #102a38 52%, #13162b 100%)",
        body_html=s4_body,
    )

    return [
        ("01-capture-annotate.png", slide1),
        ("02-pin-ocr.png", slide2),
        ("03-beautify-scroll.png", slide3),
        ("04-record-privacy.png", slide4),
    ]


def main() -> None:
    if not os.path.exists(CHROME_BIN):
        raise SystemExit(f"Google Chrome not found at {CHROME_BIN}")

    root = Path(__file__).resolve().parent.parent
    out_root = root / "dist-mas" / "screenshots"

    for lang in ("zh-Hans", "en"):
        for filename, html_doc in build_slides(root, lang):
            out_path = out_root / lang / filename
            render_html_to_png(html_doc, out_path)
            print(f"Generated {out_path.relative_to(root)}")


if __name__ == "__main__":
    main()
