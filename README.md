<div align="center">
  <img src="docs/icon.png" width="92" alt="Peek · 一眼">
  <h1>Peek · 一眼</h1>
  <p><strong>A floating ticker for US stocks, Chinese A-shares and ETFs on macOS and Windows.</strong></p>
  <p>一眼看清 A 股、美股和 ETF 的行情与持仓盈亏。</p>
  <p>macOS 14+ · Windows 10 / 11 x64 · Free / 免费</p>
  <p><a href="https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0">macOS 下载 · DMG</a> · <a href="https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0">Windows x64 下载 · ZIP</a> · <a href="#english">English</a> · <a href="#zh">简体中文</a></p>
</div>

| 平台 · Platform | 下载 · Download | 使用说明 · Guide |
| --- | --- | --- |
| macOS 14+ · Apple Silicon / Intel | [Peek 1.2.0 · DMG](https://github.com/lssserenade-lab/Peek/releases/download/v1.2.0/Peek-1.2.0-macOS.dmg) | [macOS 使用说明](https://github.com/lssserenade-lab/Peek/blob/v1.2.0/ReleaseTools/安装与使用.txt) |
| Windows 10 / 11 · x64 | [Peek 1.2.0 · ZIP](https://github.com/lssserenade-lab/Peek/releases/download/v1.2.0/Peek-1.2.0-Windows-x64.zip) | [Windows 使用说明](Windows/README.md) |

### [1.2.0 · 更新提醒与一键升级](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0)

**正在使用 1.0.0 或 1.1.0？** 请先备份持仓、退出旧版，再手动安装一次 1.2.0。原有持仓和设置会保留。

之后，一眼默认每天向 GitHub 检查一次正式版。右键菜单栏或系统托盘图标即可查看新版说明。点击「立即更新并重启」后，一眼会下载、验证并安装更新。在「通用」里可以关闭自动检查、手动检查或忽略某个版本。

**Upgrading from 1.0.0 or 1.1.0?** Back up your holdings, quit Peek and install 1.2.0 manually. Your settings and positions carry over. Peek checks GitHub daily for future releases. In **通用** (General), you can check manually, disable automatic checks or skip a release. Choose **立即更新并重启** to download, verify and install the update.

### 美股行情和美元持仓 · US quotes and positions

输入 `AAPL`、`BRK.B` 或 `QQQ` 即可查看美股行情和美东报价时间。在「浮窗外观 → 完整」中开启涨跌显示，现价右侧就会显示股票的涨跌幅和涨跌额，成本移到现价下方。这个选项默认关闭。

Peek supports US stock and ETF quotes, USD positions and an optional price change display. Choose **浮窗外观 → 完整** to see the stock’s percentage and amount change separately from your personal return.

<img src="docs/market-change.png" width="720" alt="模拟数据，左侧关闭涨跌显示，右侧开启">

| Floating ticker · 行情浮窗 | Appearance · 外观设置 |
| :---: | :---: |
| <img src="docs/quote.png" width="348" alt="完整模式下的行情、成本和盈亏区域"> | <img src="docs/appearance.png" width="342" alt="布局、背景、缩放和透明度设置"> |

macOS screenshots with demo data · 截图来自 macOS 版，使用演示数据。
<a id="english"></a>
## English

For Windows 10 / 11 x64, [download the portable ZIP](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0), extract it and run `Peek.exe`. See the [Windows guide](Windows/README.md). The Windows version uses the system tray and Ctrl + Alt + G. The instructions below cover macOS.

Keep one price in view while you work. Peek lives in the menu bar and shows the selected security in a floating window. Choose a full quote, a single line with your return, or just the price.

**The interface is in Simplified Chinese.** The [English user guide](https://github.com/lssserenade-lab/Peek/blob/v1.2.0/ReleaseTools/Quick-Start.txt) maps the controls to their Chinese labels.

### Get started

1. Download `Peek-1.2.0-macOS.dmg` from [Releases](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0). Compare the output of `shasum -a 256 Peek-1.2.0-macOS.dmg` with `SHA256.txt`. This build is not notarized by Apple. Read [Apple’s guidance](https://support.apple.com/en-us/102445) if macOS flags the download. Stop if it reports damage or malware.
2. Open the disk image, drag **一眼.app** to Applications, eject the image and launch the app. Enter a US ticker or a six-digit Chinese code, check the name and click **开始盯盘**. Peek supports US stocks and ETFs, Shanghai and Shenzhen A-shares, selected ETFs and Beijing stocks with codes starting in 920.
3. Press **Control + Option + Command + G** to toggle the window. Right-click it for settings or click the half-filled circle to adjust the layout. Click the security name to switch symbols.

### Positions and alerts

Enter purchases manually using the sliders button. The average cost includes fees across all holdings. For US securities, Peek estimates returns in USD using all recorded whole shares. US fees default to zero. For Chinese securities, estimated net profit uses only shares considered sellable on the quote date. Peek uses bid prices when the available depth covers those shares and falls back to the last price otherwise.

Price alerts are available for Chinese securities. Under **到价提醒**, set an upper or lower price. Each threshold fires once. Alerts continue while the window is hidden but only for the selected symbol. Switching symbols pauses the previous symbol’s alerts.

### Quotes and privacy

US quotes come from Tencent and Sina. Times use US Eastern time. Check the session and timestamp for delayed data. For Chinese securities, your Mac requests quotes directly from the Shanghai and Shenzhen stock exchanges. Tencent supplies fallback quotes, Shenzhen price limits and Beijing quotes. During trading hours Peek waits about five seconds after each request cycle and rejects quotes older than 15 seconds. Brief price moves, sleep and outages can cause missed alerts. The built-in calendar covers 2026 for China and 2026–2028 for US markets. Other years rely on weekdays and quote dates.

No brokerage account, API key or server setup is required. Quote providers receive the symbol. Purchases, fees, preferences and alert rules stay on this Mac. Exported JSON backups are unencrypted. Peek cannot place orders. Confirm prices, fees and available shares with your broker.

### Build from source

The source tree includes in-app updates from 1.2.0 onward. See the [release packaging guide](ReleaseTools/Updates.md).

On a Mac with a Swift compiler and the macOS SDK, run the following from the repository root. The universal binary supports arm64 and x86_64.

```bash
bash build.sh
# Optional disk image
bash ReleaseTools/package.sh
bash ReleaseTools/verify.sh
```

[App.swift](App.swift) manages the window and refresh cycle. [Quotes.swift](Quotes.swift) handles market data and fallback providers. [Market.swift](Market.swift) calculates fees and returns.

---

<a id="zh"></a>
## 简体中文

**Windows 10 / 11 x64**　解压 [Windows 便携包](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0) 后双击 `Peek.exe`，按 `Ctrl + Alt + G` 显示或隐藏。可从 Mac 版「通用」导出持仓 JSON，再到 Windows 托盘菜单的「通用设置与备份」中导入。[Windows 使用与构建说明](Windows/README.md)

以下说明适用于 macOS。

只想看价格时，可以开启低调模式，把浮窗缩到一行数字。[查看完整使用说明](https://github.com/lssserenade-lab/Peek/blob/v1.2.0/ReleaseTools/安装与使用.txt)

### 安装和第一次使用

1. 在 [macOS 1.2.0 发布页](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0) 的 **Assets** 中下载 `.dmg`，打开后将「一眼」拖进「应用程序」，推出安装盘。
2. 从「应用程序」启动，输入美股代码或六位境内证券代码，核对名称后选择「开始盯盘」。支持美股及 ETF、沪深 A 股、部分场内 ETF 和 920 开头的北交所股票。
3. 单击菜单栏图标或按 **⌃⌥⌘G** 显示或隐藏浮窗。右键打开设置，按 **⌘Q** 退出。

当前分享版未经 Apple 公证。可将 `shasum -a 256` 的文件摘要与发布页的 SHA256.txt 核对。遇到系统安全提示请阅读 [Apple 官方说明](https://support.apple.com/zh-cn/102445)。若系统提示文件损坏或有害，请停止安装。

### 按你的习惯盯盘

- **切换显示密度**　完整模式显示价格、成本和盈亏。单行模式节省空间，迷你模式只看价格。点击半黑半白的圆形按钮调整背景、大小及透明度。
- **管理买入记录**　点击滑杆按钮，分笔录入日期、价格、数量和费用。持仓按证券代码分别保存，点击股票名称即可切换。
- **估算卖出净盈亏**　美股按全部整股持仓和美元报价估算，手续费默认为零。A 股按报价日的可卖份额计算，优先使用足够的有效买盘，否则按最新价估算。含费成本价按全部持仓计算。费率及当日可卖设置请按实际情况填写。
- **设置到价提醒**　仅支持境内证券。可分别设置上限和下限。每个条件触发一次后自动清空。浮窗隐藏时仍会检查当前代码，切换代码后原提醒暂停。

### 行情和隐私

Mac 直接请求行情，无需证券账户、API Key 或自建服务器。美股报价来自腾讯和新浪，按美东时间显示盘前、盘中、盘后或夜盘状态，行情可能延迟。沪市优先查询上交所，深市优先查询深交所，腾讯行情提供备用报价、深市涨跌停价补充及北交所报价。

盘中每轮请求完成后约 5 秒再查询。A 股盘中拒绝超过 15 秒的旧报价，美股本时段的报价超过 60 秒会标注延迟。完整浮窗底部可查看来源和报价时间。网络延迟、接口变动、电脑睡眠和轮询间隔都可能导致提醒遗漏。内置节假日表覆盖 A 股 2026 年和美股 2026 至 2028 年，其他年份按工作日及报价日期辅助判断。

行情查询会向数据提供方发送证券代码。买入明细、费用、提醒和偏好保存在本机，不随行情请求发送。在「通用」中可导出持仓与费率，备份文件为明文 JSON，请妥善保管。

应用不会下单。行情和盈亏仅供参考，请以券商实际成交、费用和可卖数量为准。

### 从源码构建

如需生成更新清单，请参阅[更新包发布说明](ReleaseTools/Updates.md)。

在安装了 Swift 编译器和 macOS SDK 的 Mac 上，从仓库根目录依次运行以下命令。

```bash
bash build.sh
```

构建产物为根目录下的 `一眼.app`，包含 arm64 和 x86_64 两种架构。如需在 `发布/<版本号>/` 生成和验证本地安装包，再运行以下命令。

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
