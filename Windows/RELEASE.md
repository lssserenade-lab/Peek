## 一眼 1.0.0 · Windows 10 / 11 x64

下载下方 **Peek-1.0.0-Windows-x64.zip**，解压到固定文件夹，双击 **Peek.exe**。已包含 .NET 运行时，无需管理员权限。Mac 用户请前往 [macOS 版下载页](https://github.com/lssserenade-lab/Peek/releases/tag/v1.0.0)。

- 输入证券代码，核对名称后点击「开始盯盘」。支持完整、单行和迷你浮窗、低调模式、持仓估算和到价提醒。
- 单击系统托盘图标或按 **Ctrl + Alt + G** 显示或隐藏浮窗。右键托盘图标可打开设置或退出。
- 从 Mac 迁移时，在「通用」中导出备份，再从 Windows 版「通用设置与备份」中导入。明文 JSON 含持仓和费用，导入会替换相同代码的记录。

本构建未签名，在 macOS 上交叉编译，已检查行情和持仓逻辑及发布包完整性，尚未在 Windows 实机验证界面和系统集成。可在 PowerShell 中运行以下命令，与附件中的 `.sha256` 核对。

```powershell
Get-FileHash .\Peek-1.0.0-Windows-x64.zip -Algorithm SHA256
```

行情可能延迟或中断，仅当前代码参与到价提醒，短暂触价可能漏报。详见[使用说明](https://github.com/lssserenade-lab/Peek/blob/windows-v1.0.0/Windows/安装与使用.txt)。

---

## Peek 1.0.0 for Windows x64

Extract **Peek-1.0.0-Windows-x64.zip** and run **Peek.exe**. The .NET runtime is included. The interface is in Simplified Chinese. Use **Ctrl + Alt + G** to toggle the ticker. Right-click its tray icon for settings or to quit.

This unsigned build was cross-compiled on macOS. Core logic and packaging have been checked. The desktop UI, tray and notifications still need testing on Windows. The separate [macOS release](https://github.com/lssserenade-lab/Peek/releases/tag/v1.0.0) contains the DMG.
