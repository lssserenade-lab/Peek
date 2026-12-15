<div align="center">
  <img src="docs/icon.png" width="92" alt="一眼应用图标">
  <h1>一眼 · YiYan</h1>
  <p>在 Mac 桌面留一个小浮窗，随时看一眼 A 股和 ETF 的价格、持仓盈亏与到价提醒。</p>
  <p>macOS 14+ · Apple 芯片与 Intel · SwiftUI · 免费分享版</p>
  <p><a href="https://github.com/lssserenade-lab/YiYan/releases/latest">下载 macOS 安装包</a> · <a href="ReleaseTools/安装与使用.txt">使用说明</a> · <a href="#从源码构建">从源码构建</a></p>
</div>

| 行情浮窗 | 外观设置 |
| :---: | :---: |
| <img src="docs/quote.png" width="348" alt="完整模式下的行情、成本和盈亏区域"> | <img src="docs/appearance.png" width="342" alt="布局、背景、缩放和透明度设置"> |

截图使用演示数据。只想看价格时，可以开启低调模式，把浮窗缩到一行数字。

## 安装和第一次使用

1. 在 [最新版本](https://github.com/lssserenade-lab/YiYan/releases/latest) 的 **Assets** 中下载 `.dmg`，打开后将「一眼」拖进「应用程序」，推出安装盘。
2. 从「应用程序」启动，输入六位证券代码，核对名称后选择「开始盯盘」。支持沪深 A 股、部分场内 ETF 和 920 开头的北交所股票。
3. 单击菜单栏图标或按 **⌃⌥⌘G** 显示或隐藏浮窗。右键打开设置，按 **⌘Q** 退出。

当前分享版未经 Apple 公证。可将 `shasum -a 256` 的文件摘要与发布页的 SHA256.txt 核对。遇到系统安全提示请阅读 [Apple 官方说明](https://support.apple.com/zh-cn/102445)。若系统提示文件损坏或有害，请停止安装。

## 按你的习惯盯盘

- **切换显示密度**　完整模式显示价格、成本和盈亏。单行模式节省空间，迷你模式只看价格。点击半黑半白的圆形按钮调整背景、大小及透明度。
- **管理买入记录**　点击滑杆按钮，分笔录入日期、价格、数量和费用。持仓按证券代码分别保存，点击股票名称即可切换。
- **估算卖出净盈亏**　按报价日的可卖份额计算，优先使用足够的有效买盘，否则按最新价估算。含费成本价按全部持仓计算。费率及当日可卖设置请按实际情况填写。
- **设置到价提醒**　可分别设置上限和下限。每个条件触发一次后自动清空。浮窗隐藏时仍会检查当前代码，切换代码后原提醒暂停。

## 行情和隐私

Mac 直接请求行情，无需证券账户、API Key 或自建服务器。沪市优先查询上交所，深市优先查询深交所，腾讯行情提供备用报价、深市涨跌停价补充及北交所报价。

盘中每轮请求完成后约 5 秒再查询，盘中超过 15 秒的旧报价会被拒绝。完整浮窗底部可查看来源和报价时间。网络延迟、接口变动、电脑睡眠和轮询间隔都可能导致提醒遗漏。内置节假日表覆盖 2026 年，其他年份按工作日及报价日期辅助判断。

行情查询会向数据提供方发送证券代码。买入明细、费用、提醒和偏好保存在本机，不随行情请求发送。在「通用」中可导出持仓与费率，备份文件为明文 JSON，请妥善保管。

应用不会下单。行情和盈亏仅供参考，请以券商实际成交、费用和可卖数量为准。

## 从源码构建

在安装了 Swift 编译器和 macOS SDK 的 Mac 上，从仓库根目录依次运行以下命令。测试脚本会读取构建生成的应用图标。

```bash
bash build.sh
bash ReleaseTools/test.sh
```

构建产物为根目录下的 `一眼.app`，包含 arm64 和 x86_64 两种架构。如需生成和验证本地安装包，再运行以下命令。

```bash
bash ReleaseTools/package.sh
bash ReleaseTools/verify.sh
```

| 源码 | 职责 |
| --- | --- |
| [App.swift](App.swift) · [Switcher.swift](Switcher.swift) | 菜单栏、浮窗、选股和刷新调度 |
| [Quotes.swift](Quotes.swift) · [Market.swift](Market.swift) | 行情解析、数据源切换、交易时段和费用计算 |
| [Holdings.swift](Holdings.swift) · [ReleaseFeatures.swift](ReleaseFeatures.swift) | 持仓编辑、备份、快捷键和到价提醒 |
| [Appearance.swift](Appearance.swift) · [Preferences.swift](Preferences.swift) | 外观、窗口布局和偏好设置 |
