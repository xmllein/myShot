# Security Policy

## Security Model

**myShot** is designed to be **100% local-first**:
- It makes **no network requests** and contains no telemetry or analytics.
- All screen captures, recordings, OCR text recognition, and configuration files stay strictly on the user's Mac.
- macOS **Screen & System Audio Recording** and optional **Accessibility**, **Microphone**, and **Camera** permissions are used solely for user-initiated capture, recording (including audio mixing and PiP webcam), and auto-scroll actions.

## Supported Versions

| Version | Supported |
| :--- | :--- |
| `0.3.x` (latest) | :white_check_mark: |
| `< 0.3.0` | :x: |

## Reporting a Vulnerability

If you discover a security vulnerability in myShot (such as unsafe file handling, privilege escalation, clipboard/data leakage, or memory-safety issues), **please do not open a public GitHub issue**.

Instead, report it privately using **GitHub Security Advisories**:
- Go to the repository's **Security** tab → **Advisories** → **Report a vulnerability** (`https://github.com/xmllein/myShot/security/advisories/new`).

### What to Include
- A clear description of the vulnerability and potential impact.
- Affected myShot version and macOS version / architecture (`arm64` or `x86_64`).
- Steps to reproduce or a minimal proof of concept.

### Response Timeline
- **Acknowledgement**: Within 3 business days.
- **Triage & Fix**: Critical and high-severity issues will be prioritized for a patch release and disclosed responsibly once a fix is available.
