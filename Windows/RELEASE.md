## 一眼 1.2.0 · Windows 10 / 11 x64

下载下方 **Peek-1.2.0-Windows-x64.zip**，解压到当前用户可写的固定文件夹，双击 **Peek.exe**。已包含 .NET 运行时，无需管理员权限。Mac 用户请前往 [macOS 版下载页](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0)。

- 请手动安装一次 1.2.0 并保留 `Peek.exe` 文件名。之后可右键托盘图标查看新版，或在「通用」中检查更新。
- 输入美股代码或境内证券代码，核对名称后点击「开始盯盘」。支持美元持仓和可选的涨跌显示。
- 单击系统托盘图标或按 **Ctrl + Alt + G** 显示或隐藏浮窗。右键托盘图标可打开设置或退出。
- 从 Mac 迁移时，在「通用」中导出备份，再从 Windows 版「通用设置与备份」中导入。明文 JSON 含持仓和费用，导入会替换相同代码的记录。

Windows 版未签名。可在 PowerShell 中运行以下命令，与附件中的 `.sha256` 核对。

```powershell
Get-FileHash .\Peek-1.2.0-Windows-x64.zip -Algorithm SHA256
```

行情可能延迟或中断，到价提醒仅适用于当前选中的境内证券，短暂触价可能漏报。详见[使用说明](https://github.com/lssserenade-lab/Peek/blob/v1.2.0/Windows/安装与使用.txt)。

---

## Peek 1.2.0 for Windows x64

Extract **Peek-1.2.0-Windows-x64.zip** and run **Peek.exe**. The .NET runtime is included. The interface is in Simplified Chinese. Use **Ctrl + Alt + G** to toggle the ticker. Right-click its tray icon for settings or to quit.

This build is unsigned. US quotes may be delayed. Price alerts apply only to Chinese securities. Both the Windows ZIP and macOS DMG are available on the [release page](https://github.com/lssserenade-lab/Peek/releases/tag/v1.2.0).
