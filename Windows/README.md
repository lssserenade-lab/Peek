# 一眼 · Windows 版

适用于 Windows 10 / 11 x64。使用 C#、WPF 和系统托盘，中文界面与原版一致。磨砂背景用半透明渐变近似，低调模式、无底和深浅文字可单独设置。程序无需管理员权限，发布包内置 .NET，未进行代码签名。

## 使用

从 [1.2.0 发布页](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0) 下载 `Peek-1.2.0-Windows-x64.zip`，解压到当前用户可写的固定目录，双击 `Peek.exe`。输入 `AAPL`、`QQQ` 或六位境内证券代码，核对名称后点击「开始盯盘」。

从 1.0.0 或 1.1.0 升级时，请先备份持仓并退出旧版，手动安装 1.2.0。请保留 `Peek.exe` 文件名。之后可右键托盘图标查看新版，或在「通用」中检查更新。

美股按美东时间显示交易时段，支持以美元记录持仓和费用。进入「浮窗外观 → 完整」可开启股票涨跌幅和涨跌额。到价提醒仅适用于境内证券。[查看安装与使用说明](安装与使用.txt)

| 操作 | Windows |
| --- | --- |
| 显示或隐藏浮窗 | 单击系统托盘图标，或按 Ctrl + Alt + G |
| 切换代码、管理持仓 | 点击名称或滑杆按钮，也可右键托盘图标 |
| 打开设置 | 右键行情浮窗，或按 Ctrl + 逗号 |
| 缩放 | Ctrl + 加号或减号 |
| 临时查看完整行情 | 双击单行或迷你浮窗，按 Esc 返回 |
| 隐藏或退出 | Ctrl + W 隐藏，Ctrl + Q 退出 |

数据保存在当前账户的 `%LOCALAPPDATA%\Peek\settings.json`。Mac 和 Windows 通过「通用」中的 JSON 导入导出迁移持仓和费率。手动导入会替换相同代码的记录，其他代码保持不变。请勿分享明文备份。

## 从源码构建

生成更新清单的方法见[更新包发布说明](../ReleaseTools/Updates.md)。

在仓库根目录使用 .NET 10 SDK。首次构建需要连接 NuGet。可在 Windows 或 macOS 运行以下命令，界面只能在 Windows 运行。

```sh
dotnet publish Windows/Peek/Peek.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true -p:DebugType=None -o .build/peek-win-x64
```

生成的程序位于 `.build/peek-win-x64/Peek.exe`。另可使用 Python 3 在项目根目录执行 `python3 Windows/package.py`，验证可执行文件架构和内嵌组件，将程序、说明和运行时许可文件打包至 `发布/<版本号>/`，并生成 SHA-256。Windows 上也可用 `py -3 Windows/package.py`。
