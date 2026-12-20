# Antigravity Island

这个分支基于 [Antigravity Tools v5.0.7](https://github.com/lbjlaq/Antigravity-Manager/releases/tag/v5.0.7)，将 Mini 和完整控制台放在 Mac 屏幕顶部。灵动岛由 SwiftUI 和 AppKit 实现，所有业务页面和操作都来自 Antigravity。应用可以独立运行。

[下载 Apple 芯片版本](https://github.com/Jerrywang1109NTU/Antigravity-Island/releases/tag/island-5.0.7-preview.1) · [分享海报](island/share-zh.png)

## 启动

1. 从菜单栏或 Mini 面板彻底退出原版 Antigravity Tools。红色关闭按钮通常只隐藏控制台。Antigravity Island 和 NotchPilot 各自独立，都使用刘海正中区域。建议按需分别运行，避免入口重叠。
2. 打开 `Antigravity Island.app`。默认贴着刘海启动。没有刘海时，入口位于主屏幕顶部中央。
3. 点击顶部展开 Mini。点「打开主控制台」会在原地展开账号管理、代理、日志、统计和设置页面。若已打开独立控制台，则直接切换到现有窗口。

原版 Antigravity Tools 和 Antigravity Island 沿用同一个应用标识、单实例保护和账号数据目录。后打开的版本可能直接唤起先启动的版本。保留两个应用时，请从各自路径启动。切回原版前先退出灵动岛版，重要数据建议预先备份。灵动岛版保留更新检查，改为手动查看上游发布页，避免自动安装原版覆盖灵动岛。

## 操作

| 操作 | 效果 |
| --- | --- |
| 悬停在刘海中央 | 略微展开。移到左右两侧可分别查看 Claude 和 Gemini 剩余额度。使用托盘的实际数据，没有配额时显示展开提示 |
| 点击刘海或预览 | 在原地展开 Mini。可以切换客户端、查看账号池、切换账号、刷新额度和管理轻量模式 |
| 移出面板 | 通常约 0.4 秒后收起。点击展开后至少保持 2 秒。拖曳、系统对话框、面板中正在编辑的输入框和弹窗可暂缓自动收起 |
| 点击图钉 | Mini 与岛内控制台共用固定状态。主动收起后取消固定，下次打开恢复自动收起 |
| ⌘1 至 ⌘5 | 在 Mini 中依次切换经典款、IDE、CLI、插件和账号池。岛内控制台按当前可见的导航顺序支持 ⌘1 至 ⌘9 |
| ⌘F | 在 Mini 前四个客户端标签中按邮箱、名称或备注筛选账号。在岛内控制台的账号管理页聚焦原有搜索框 |
| Esc | 在 Mini 中先清空搜索，再退出账号列表，最后收起面板。控制台优先处理菜单、弹窗及输入框。也可点 Mini 的 × 或控制台顶部的上箭头直接收起 |
| 从 Finder 拖入文件 | 拖到顶部入口后松开，临时显示文件条。可把文件拖出，移出面板后约 5 秒收起。清空或收起会丢弃引用，不复制、删除或自动导入文件 |
| 点「打开主控制台」 | 灵动岛向下扩大，直接显示原有控制台。右上角可缩回 Mini、在独立窗口打开、收起 |
| 点菜单栏图标 | 按原托盘偏好打开 Mini 或独立控制台。免打扰登录启动延续原设置，显式打开后再显示灵动岛 |
| 设置 → 通用 → 顶部灵动岛 | 关闭后恢复独立 Mini 和主窗口。再次开启可立即恢复顶部入口 |

## 从源码构建

需要 macOS 14 或以上、Xcode 及 macOS SDK、CMake、Rust stable 和 Node.js 20.19+ 或 22.12+。在 macOS 上运行以下命令。

```sh
git clone --branch macos-dynamic-island https://github.com/Jerrywang1109NTU/Antigravity-Island.git
cd Antigravity-Island
npm ci
npm run build
(cd src-tauri && cargo build --release --locked --bins)
./src-tauri/macos/package.sh release
```

生成的 `src-tauri/target/release/bundle/macos/Antigravity Island.app` 采用本机临时签名，未进行 Apple 公证。源代码和改动沿用 [CC BY-NC-SA 4.0](../LICENSE)。

### 制作 DMG

用上面的命令生成应用包后，在仓库根目录运行以下命令。磁盘映像会放入临时目录。公开分发时建议在构建前设置 Rust 和 C/C++ 的路径映射，避免编译诊断信息包含本机用户名。

```sh
out="$(mktemp -d)"
python3 -m venv "$out/env"
"$out/env/bin/python" -m pip install 'dmgbuild==2.0.0'
"$out/env/bin/dmgbuild" -s src-tauri/macos/dmg-settings.py "Antigravity Island" "$out/Antigravity-Island.dmg"
hdiutil verify "$out/Antigravity-Island.dmg"
shasum -a 256 "$out/Antigravity-Island.dmg"
```

## 实现与验证

`src-tauri/macos/Island/IslandHost.swift` 管理屏幕安全区、命中区域、悬停与窗口切换。`IslandView.swift` 绘制原生轮廓与额度摘要。`src-tauri/src/modules/island.rs` 在主线程对接 Tauri。两个 WKWebView 按需移入同一个原生面板，离开时归还原始窗口。这样可以保存页面状态和 IPC 通道，并复用原有账号服务与代理进程。

在已登录桌面的 Mac 上执行以下检查。原生测试使用测试进程中的两个空白 WebView 和本地输入事件，覆盖屏幕定位、预览、点击、拖放、编辑保护、跨视图固定、焦点切换、收起、放大、还原和禁用。与原版并行运行完整调试应用时，需要另外隔离编译时应用标识、用户目录、数据目录和监听端口。

```sh
node scripts/test-island-keys.mjs
cd src-tauri
out="$(mktemp -d)"
mkdir -p "$out/home"
./macos/build-island.sh "$out" "$(uname -m)" test
HOME="$out/home" CFFIXED_USER_HOME="$out/home" "$out/IslandTests"
ABV_DATA_DIR="$out/data" ABV_DATA_DIR_POINTER_FILE="$out/location" ABV_SILENT_MODE=1 \
  cargo test --locked --lib -- modules::island::tests modules::lightweight::tests modules::startup_quiet::tests modules::tray::tests modules::account::tests::empty_pool_has_no_active_clients --test-threads=1
```
