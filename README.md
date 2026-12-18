<div align="center">
  <img src="docs/icon.png" width="92" alt="Peek · 一眼">
  <h1>Peek · 一眼</h1>
  <p><strong>A floating ticker for macOS and Windows · US quotes available in beta.</strong></p>
  <p>看一眼 A 股和 ETF 的价格、持仓盈亏与到价提醒。测试版新增美股行情与美元持仓。</p>
  <p>macOS 14+ · Windows 10 / 11 x64 · Free / 免费</p>
  <p><a href="https://github.com/lssserenade-lab/Peek/releases/tag/v1.0.0">macOS 下载 · DMG</a> · <a href="https://github.com/lssserenade-lab/Peek/releases/tag/windows-v1.0.0">Windows x64 下载 · ZIP</a> · <a href="#english">English</a> · <a href="#zh">简体中文</a></p>
</div>

| 平台 · Platform | 下载 · Download | 使用说明 · Guide |
| --- | --- | --- |
| macOS 14+ · Apple Silicon / Intel | [Peek 1.0.0 · DMG](https://github.com/lssserenade-lab/Peek/releases/download/v1.0.0/Peek-1.0.0-macOS.dmg) | [macOS 使用说明](https://github.com/lssserenade-lab/Peek/blob/v1.0.0/ReleaseTools/安装与使用.txt) |
| Windows 10 / 11 · x64 | [Peek 1.0.0 · ZIP](https://github.com/lssserenade-lab/Peek/releases/download/windows-v1.0.0/Peek-1.0.0-Windows-x64.zip) | [Windows 使用说明](Windows/README.md) |

### [1.1.0 Beta 2 · 美股测试版 / US quotes](https://github.com/lssserenade-lab/Peek/releases/tag/v1.1.0-beta.2)

[下载 Mac 测试版 · DMG](https://github.com/lssserenade-lab/Peek/releases/download/v1.1.0-beta.2/Peek-1.1.0-beta.2-macOS.dmg) · [下载 Windows 测试版 · ZIP](https://github.com/lssserenade-lab/Peek/releases/download/v1.1.0-beta.2/Peek-1.1.0-beta.2-Windows-x64.zip) · [校验文件与测试范围](https://github.com/lssserenade-lab/Peek/releases/tag/v1.1.0-beta.2)

输入 `AAPL`、`BRK.B` 或 `QQQ` 即可查看美股行情。在「浮窗外观 → 完整」可开启股票涨跌幅和涨跌额。美元持仓支持整股，默认手续费为零。美股暂不支持到价提醒。

**试用前请退出稳定版。** 测试版与 1.0.0 分开保存设置和持仓。如需迁移，可从稳定版「通用」导出备份再到测试版导入。请保留原备份，含美股的备份无法直接导回 1.0.0。[Mac 测试版说明](ReleaseTools/安装与使用.txt) · [Windows 测试版说明](Windows/安装与使用.txt)

The beta adds US stock and ETF quotes from Tencent and Sina, USD positions and optional market changes. US quotes use Eastern time and may be delayed. US alerts are unavailable. Quit the stable version first. The beta uses separate settings. See the [beta guide](ReleaseTools/Quick-Start.txt).

<img src="docs/market-change.png" width="720" alt="模拟数据，左侧关闭涨跌显示，右侧开启">

### 1.0.0 · 稳定版 / Stable

| Floating ticker · 行情浮窗 | Appearance · 外观设置 |
| :---: | :---: |
| <img src="docs/quote.png" width="348" alt="完整模式下的行情、成本和盈亏区域"> | <img src="docs/appearance.png" width="342" alt="布局、背景、缩放和透明度设置"> |

macOS screenshots with demo data · 截图来自 macOS 版，使用演示数据。
<a id="english"></a>
## English

For Windows 10 / 11 x64, [download the portable ZIP](https://github.com/lssserenade-lab/Peek/releases/tag/windows-v1.0.0), extract it and run `Peek.exe`. See the [Windows guide](Windows/README.md). The Windows version uses the system tray and Ctrl + Alt + G. The instructions below cover macOS.

Keep one price in view while you work. Peek lives in the menu bar and shows the selected security in a floating window. Choose a full quote, a single line with your return, or just the price.

**The interface is in Simplified Chinese.** The [English user guide](https://github.com/lssserenade-lab/Peek/blob/v1.0.0/ReleaseTools/Quick-Start.txt) maps the controls to their Chinese labels.

### Get started

1. Download `Peek-1.0.0-macOS.dmg` from [Releases](https://github.com/lssserenade-lab/Peek/releases/tag/v1.0.0). Compare the output of `shasum -a 256 Peek-1.0.0-macOS.dmg` with `SHA256.txt`. This build is not notarized by Apple. Read [Apple’s guidance](https://support.apple.com/en-us/102445) if macOS flags the download. Stop if it reports damage or malware.
2. Open the disk image, drag **一眼.app** to Applications, eject the image and launch the app. Enter a six-digit code, check the name and click **开始盯盘**. Peek supports Shanghai and Shenzhen A-shares, selected ETFs and Beijing stocks with codes starting in 920.
3. Press **Control + Option + Command + G** to toggle the window. Right-click it for settings or click the half-filled circle to adjust the layout. Click the security name to switch symbols.

### Positions and alerts

Enter purchases manually using the sliders button. The average cost includes fees across all holdings. Estimated net profit uses only shares considered sellable on the quote date. Peek uses bid prices when the available depth covers those shares and falls back to the last price otherwise.

Under **到价提醒**, set an upper or lower price. Each threshold fires once. Alerts continue while the window is hidden but only for the selected symbol. Switching symbols pauses the previous symbol’s alerts.

### Quotes and privacy

Your Mac requests quotes directly from the Shanghai and Shenzhen stock exchanges. Tencent supplies fallback quotes, Shenzhen price limits and Beijing quotes. During trading hours Peek waits about five seconds after each request cycle and rejects quotes older than 15 seconds. Brief price moves, sleep and outages can cause missed alerts. The built-in holiday calendar covers 2026. Other years rely on weekdays and quote dates.

No brokerage account, API key or server setup is required. Quote providers receive the symbol. Purchases, fees, preferences and alert rules stay on this Mac. Exported JSON backups are unencrypted. Peek cannot place orders. Confirm prices, fees and available shares with your broker.

### Build and test the beta

On a Mac with a Swift compiler and the macOS SDK, run the following from the repository root. Build first because the tests read the app icon. The universal binary supports arm64 and x86_64.

```bash
bash build.sh
bash ReleaseTools/test.sh
# Optional disk image
bash ReleaseTools/package.sh
bash ReleaseTools/verify.sh
```

[App.swift](App.swift) manages the window and refresh cycle. [Quotes.swift](Quotes.swift) handles market data and fallback providers. [Market.swift](Market.swift) calculates fees and returns.

---

<a id="zh"></a>
## 简体中文

**Windows 10 / 11 x64**　解压 [Windows 便携包](https://github.com/lssserenade-lab/Peek/releases/tag/windows-v1.0.0) 后双击 `Peek.exe`，按 `Ctrl + Alt + G` 显示或隐藏。可从 Mac 版「通用」导出持仓 JSON，再到 Windows 托盘菜单的「通用设置与备份」中导入。[Windows 使用与构建说明](Windows/README.md)

以下说明适用于 macOS。

只想看价格时，可以开启低调模式，把浮窗缩到一行数字。[查看完整使用说明](https://github.com/lssserenade-lab/Peek/blob/v1.0.0/ReleaseTools/安装与使用.txt)

### 安装和第一次使用

1. 在 [macOS 1.0.0 发布页](https://github.com/lssserenade-lab/Peek/releases/tag/v1.0.0) 的 **Assets** 中下载 `.dmg`，打开后将「一眼」拖进「应用程序」，推出安装盘。
2. 从「应用程序」启动，输入六位证券代码，核对名称后选择「开始盯盘」。支持沪深 A 股、部分场内 ETF 和 920 开头的北交所股票。
3. 单击菜单栏图标或按 **⌃⌥⌘G** 显示或隐藏浮窗。右键打开设置，按 **⌘Q** 退出。

当前分享版未经 Apple 公证。可将 `shasum -a 256` 的文件摘要与发布页的 SHA256.txt 核对。遇到系统安全提示请阅读 [Apple 官方说明](https://support.apple.com/zh-cn/102445)。若系统提示文件损坏或有害，请停止安装。

### 按你的习惯盯盘

- **切换显示密度**　完整模式显示价格、成本和盈亏。单行模式节省空间，迷你模式只看价格。点击半黑半白的圆形按钮调整背景、大小及透明度。
- **管理买入记录**　点击滑杆按钮，分笔录入日期、价格、数量和费用。持仓按证券代码分别保存，点击股票名称即可切换。
- **估算卖出净盈亏**　按报价日的可卖份额计算，优先使用足够的有效买盘，否则按最新价估算。含费成本价按全部持仓计算。费率及当日可卖设置请按实际情况填写。
- **设置到价提醒**　可分别设置上限和下限。每个条件触发一次后自动清空。浮窗隐藏时仍会检查当前代码，切换代码后原提醒暂停。

### 行情和隐私

Mac 直接请求行情，无需证券账户、API Key 或自建服务器。沪市优先查询上交所，深市优先查询深交所，腾讯行情提供备用报价、深市涨跌停价补充及北交所报价。

盘中每轮请求完成后约 5 秒再查询，盘中超过 15 秒的旧报价会被拒绝。完整浮窗底部可查看来源和报价时间。网络延迟、接口变动、电脑睡眠和轮询间隔都可能导致提醒遗漏。内置节假日表覆盖 2026 年，其他年份按工作日及报价日期辅助判断。

行情查询会向数据提供方发送证券代码。买入明细、费用、提醒和偏好保存在本机，不随行情请求发送。在「通用」中可导出持仓与费率，备份文件为明文 JSON，请妥善保管。

应用不会下单。行情和盈亏仅供参考，请以券商实际成交、费用和可卖数量为准。

### 从源码构建测试版

在安装了 Swift 编译器和 macOS SDK 的 Mac 上，从仓库根目录依次运行以下命令。测试脚本会读取构建生成的应用图标。

```bash
bash build.sh
bash ReleaseTools/test.sh
```

构建产物为根目录下的 `一眼测试版.app`，包含 arm64 和 x86_64 两种架构。如需在 `发布/测试版/` 生成和验证本地安装包，再运行以下命令。

```bash
bash ReleaseTools/package.sh
bash ReleaseTools/verify.sh
```

| 源码 | 职责 |
| --- | --- |
| [App.swift](App.swift) · [Switcher.swift](Switcher.swift) | 菜单栏、浮窗、选股和刷新调度 |
| [USMarket.swift](USMarket.swift) · [USMarket.cs](Windows/Core/USMarket.cs) | 美股行情源切换、涨跌基准和美东交易时段 |
| [Quotes.swift](Quotes.swift) · [Market.swift](Market.swift) | 行情解析、数据源切换、交易时段和费用计算 |
| [Holdings.swift](Holdings.swift) · [ReleaseFeatures.swift](ReleaseFeatures.swift) | 持仓编辑、备份、快捷键和到价提醒 |
| [Appearance.swift](Appearance.swift) · [Preferences.swift](Preferences.swift) | 外观、窗口布局和偏好设置 |
