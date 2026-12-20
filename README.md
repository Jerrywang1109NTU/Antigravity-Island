# Antigravity Island

[**Download for Mac · 下载 DMG**](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/download/island-5.0.7-preview.1/Antigravity-Island-5.0.7-preview.1-arm64.dmg)　·　[简体中文](README_ZH.md)　·　[Release notes & checksum](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/tag/island-5.0.7-preview.1)

**Apple silicon · macOS 14 or later · Community preview · Not notarized by Apple**

![Antigravity Island showing the Mini panel at the top of a Mac display](docs/island/hero-en.png)

Move the pointer to the top of your Mac to check your remaining Claude or Gemini quota. Click to switch accounts, then move away to get back to work. On displays without a notch, the island sits at the top center.

| At rest | Hover over the right side |
| :---: | :---: |
| <img src="docs/island/compact.png" alt="Collapsed island with two quota rings" width="289"> | <img src="docs/island/hover.png" alt="Gemini quota shown on hover" width="309"> |

*The interface is rendered with a demo account and sample quotas. Actual availability depends on your account and provider.*

## Install

1. Back up your existing account data. Quit Antigravity Tools from its menu bar menu. The two builds share an app identifier, a single running instance and the same account directory.
2. Open the [disk image](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/download/island-5.0.7-preview.1/Antigravity-Island-5.0.7-preview.1-arm64.dmg) and drag **Antigravity Island** to **Applications**. Launch it from there.
3. Click the notch. If the panel is hidden, enable the island in the general settings. Quit other notch apps if their controls overlap.

This preview uses an ad hoc signature. macOS may block it on first launch. Review [Apple’s guidance](https://support.apple.com/en-us/102445) and the [SHA-256 checksum](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/download/island-5.0.7-preview.1/SHA256SUMS.txt) before deciding whether to open it. You can also [build from source](docs/MACOS_ISLAND.md).

## From a quick glance to the full console

- **Hover** on the left for Claude or the right for Gemini. Click to open Mini. Pin the panel to keep it open.
- **Press ⌘1–5** to move between Classic, IDE, CLI, Plugin and the account pool. Use **⌘F** in a client tab to find an account.
- **Open the dashboard** to manage accounts, proxies, logs, usage and settings. Return to Mini or open a separate window. **Esc** backs out of search before collapsing the panel.
- **Drop files** onto the notch to hold them temporarily. Drag them out before closing the panel. Closing clears the references and leaves the originals alone.

<details>
<summary>See the full dashboard with sample data</summary>

![Antigravity dashboard expanded inside the notch](docs/island/dashboard.png)

</details>

[View Mini at full size](docs/island/mini-en.png) · [Build and test](docs/MACOS_ISLAND.md) · [Upstream documentation](https://github.com/lbjlaq/Antigravity-Manager/blob/v5.0.7/README.md)

## Credits and license

Based on [Antigravity Tools v5.0.7](https://github.com/lbjlaq/Antigravity-Manager/releases/tag/v5.0.7) by [lbjlaq and contributors](https://github.com/lbjlaq/Antigravity-Manager). [Jerrywang1109NTU](https://github.com/Jerrywang1109NTU) added the native SwiftUI and AppKit island, integrated the existing Mini and console, and adapted the macOS packaging. The app works independently of NotchPilot.

Copyright © 2024-2026 Antigravity Team. This independent fork and its changes are distributed under [CC BY-NC-SA 4.0](LICENSE) for noncommercial use with attribution and share-alike terms. [License summary](https://creativecommons.org/licenses/by-nc-sa/4.0/).
