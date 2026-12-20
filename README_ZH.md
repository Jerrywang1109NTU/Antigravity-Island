# Antigravity Island · Mac 灵动岛版

[**下载 Mac 版 DMG**](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/download/island-5.0.7-preview.1/Antigravity-Island-5.0.7-preview.1-arm64.dmg)　·　[发布说明与校验值](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/tag/island-5.0.7-preview.1)　·　[English](README.md)

**适用 Apple 芯片 Mac · macOS 14 或更高版本 · 社区预览版 · 未经 Apple 公证**

![Antigravity Island 在 Mac 顶部展开 Mini 面板](docs/island/hero-zh.png)

写代码时想看 Gemini 还剩多少额度？把鼠标移到刘海右侧就能看到。要切换账号，点一下展开 Mini。移开鼠标，面板自动收起。没有刘海的显示器也能用，入口在屏幕顶部正中。

| 收起时 | 鼠标移到右侧 |
| :---: | :---: |
| <img src="docs/island/compact.png" alt="收起时显示两个额度环" width="289"> | <img src="docs/island/hover.png" alt="右侧展开 Gemini 配额" width="309"> |

*图片使用真实界面和演示数据。实际额度及模型可用性以账号与服务商返回的结果为准。*

## 安装

1. 如果装过 Antigravity Tools，先备份账号数据，再从菜单栏彻底退出原版。两个版本共用应用标识和账号目录，一次只能运行一个版本。
2. 打开 [DMG 安装包](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/download/island-5.0.7-preview.1/Antigravity-Island-5.0.7-preview.1-arm64.dmg)，把 **Antigravity Island** 拖进「应用程序」，从那里启动。
3. 点击刘海展开 Mini。若入口隐藏，可在「设置 → 通用」开启「顶部灵动岛」。使用其他刘海工具时，请留意入口是否重叠。

此预览版采用本机临时签名，首次打开可能被 macOS 拦截。请先核对 [SHA-256 校验值](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/download/island-5.0.7-preview.1/SHA256SUMS.txt)，参阅 [Apple 的安全说明](https://support.apple.com/zh-cn/102445) 后自行决定是否打开。也可以[用源码构建](docs/MACOS_ISLAND.md)。

## 常用操作

- **悬停查看额度**。左边是 Claude，右边是 Gemini。点击展开 Mini，点图钉可以保持面板展开。
- **快速切换账号**。用 ⌘1 至 ⌘5 切换经典款、IDE、CLI、插件和账号池。在前四个标签按 ⌘F，可按邮箱、名称或备注查找。
- **打开主控制台**。账号管理、代理、日志、用量统计和设置都能在岛内使用，也可以单独开窗。按 Esc 会先退出搜索，再收起面板。
- **暂存文件**。把文件拖到顶部入口，切换到目标窗口后再拖出。面板收起时只清空临时引用，原文件保留。

<details>
<summary>展开查看完整控制台截图（演示数据）</summary>

![灵动岛内的 Antigravity 完整控制台](docs/island/dashboard.png)

</details>

[Mini 原图](docs/island/mini.png) · [使用与构建指南](docs/MACOS_ISLAND.md) · [原版功能文档](https://github.com/lbjlaq/Antigravity-Manager/blob/v5.0.7/README_ZH.md)

## 项目来源与许可

基于 [lbjlaq 和贡献者](https://github.com/lbjlaq/Antigravity-Manager) 的 [Antigravity Tools v5.0.7](https://github.com/lbjlaq/Antigravity-Manager/releases/tag/v5.0.7)。[Jerrywang1109NTU](https://github.com/Jerrywang1109NTU) 使用 SwiftUI 和 AppKit 新增了原生灵动岛、Mini 与完整控制台的切换交互，并适配了 macOS 安装包。本项目可独立运行，无需安装 NotchPilot。

Copyright © 2024-2026 Antigravity Team. 本分支和改动沿用 [CC BY-NC-SA 4.0](LICENSE)，须署名、仅限非商业使用、按相同方式共享。详见[许可说明](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh-hans)。
