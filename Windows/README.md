# 一眼 · Windows 版

适用于 Windows 10 / 11 x64。使用 C#、WPF 和系统托盘，中文界面与原版一致。磨砂背景用半透明渐变近似，低调模式、无底和深浅文字可单独设置。程序无需管理员权限，发布包内置 .NET，未进行代码签名。

## 使用

从 [Windows 发布页](https://github.com/lssserenade-lab/Peek/releases/tag/windows-v1.0.0) 下载并解压 `Peek-1.0.0-Windows-x64.zip`，双击 `Peek.exe`。输入证券代码，核对名称后选择「开始盯盘」。

[下载 Windows 1.1.0 Beta 2](https://github.com/lssserenade-lab/Peek/releases/tag/v1.1.0-beta.2)，新增美股行情、美元持仓和完整浮窗的涨跌显示开关。请先退出正式版，再打开测试版。测试版使用独立的 `settings-beta.json`，详见[测试版安装与使用](安装与使用.txt)。

| 操作 | Windows |
| --- | --- |
| 显示或隐藏浮窗 | 单击系统托盘图标，或按 Ctrl + Alt + G |
| 切换代码、管理持仓 | 点击名称或滑杆按钮，也可右键托盘图标 |
| 打开设置 | 右键行情浮窗，或按 Ctrl + 逗号 |
| 缩放 | Ctrl + 加号或减号 |
| 临时查看完整行情 | 双击单行或迷你浮窗，按 Esc 返回 |
| 隐藏或退出 | Ctrl + W 隐藏，Ctrl + Q 退出 |

正式版数据保存在当前账户的 `%LOCALAPPDATA%\Peek\settings.json`。Mac 和 Windows 通过「通用」中的 JSON 导入导出迁移持仓和费率。手动导入会替换相同代码的记录，其他代码保持不变。请勿分享明文备份。

## 构建和验证

在仓库根目录使用 .NET 10 SDK。首次构建需要连接 NuGet。可在 Windows 或 macOS 运行以下命令，界面只能在 Windows 运行。

```sh
dotnet run --project Windows/Checks -c Release
dotnet publish Windows/Peek/Peek.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true -p:DebugType=None -o .build/peek-win-x64
```

生成的程序位于 `.build/peek-win-x64/Peek.exe`。另可使用 Python 3 在项目根目录执行 `python3 Windows/package.py`，验证可执行文件架构和内嵌组件，将程序、说明和运行时许可文件打包至 `发布/测试版/`，并生成 SHA-256。Windows 上也可用 `py -3 Windows/package.py`。

离线检查涵盖交易时段、买盘、费用、T+1、同日买卖、提醒、持仓隔离和备份。运行 `dotnet run --project Windows/Checks -c Release -- --online` 会额外向行情服务请求沪深北和美股共五个示例代码，任何一个未取得有效报价时返回非零退出码。

### Windows 实机验收

1. 在干净的 Windows 用户账户下解压，双击程序，检查欢迎页、托盘图标和中文输入。核对沪深股票、ETF 及 920 开头代码的预览和切换。再输入 AAPL、QQQ，确认美元报价、美东时间和时段，重启后从「最近查看」切回原代码。
2. 录入上个交易日和当日的两笔模拟持仓，核对可卖市值、锁定部分和含费成本。编辑、移除记录，切换代码后再切回。导出后在另一账户导入，确认不会影响无关代码。
3. 调整三种布局、四种背景和不透明度。验证低调模式单击恢复、双击查看详情、拖动不触发恢复。在不同缩放比例的屏幕之间拖动窗口。
4. 盘中用模拟提醒检查托盘未读标记、通知和单次触发。确认隐藏后保持查询、切换后暂停原代码。断网验证过期提示，恢复网络后手动刷新。
5. 测试快捷键开关、冲突提示、登录启动和退出。完成后关闭测试账户的登录启动项。
