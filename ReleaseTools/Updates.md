# 一眼版本更新

从 1.2.0 起，用户可以在「通用」中检查更新。每次成功后约 24 小时再自动检查。手动检查会重新显示已忽略的版本。应用只读取固定仓库的 GitHub 最新正式版，支持 `v主版本.次版本.修订号` 标签。上传文件前请先创建草稿，附件齐备后再公开并设为最新版本。

## 发布准备

1. 更新 `ReleaseTools/version.txt`、`ReleaseTools/UpdateNotes.txt`、安装说明和下载链接。更新说明使用不超过 600 字节的 UTF-8 纯文本。同步递增 `build.sh` 里的 CFBundleVersion 和 `Windows/Peek/app.manifest` 里的版本。
2. 在 Mac 上运行 `bash build.sh`、`bash ReleaseTools/package.sh` 和 `bash ReleaseTools/verify.sh`。按 [Windows 构建说明](../Windows/README.md) 生成单文件程序并运行 `python3 Windows/package.py`。
3. 在签名机上从项目根目录运行 `python3 ReleaseTools/sign-update.py`。生成清单后重新打包任何一个平台都需要重新签名。签名工具使用本机的私钥，可用环境变量 `PEEK_SIGNING_KEY` 指定密钥文件路径。
4. 在同一个正式版下上传以下五个文件，保持文件名不变。这里用 1.2.0 举例。

```
Peek-1.2.0-macOS.dmg
SHA256.txt
Peek-1.2.0-Windows-x64.zip
Peek-1.2.0-Windows-x64.sha256
Peek-Update.json
```

## 签名和兼容性

清单包含原始 JSON 内容及其 ECDSA P-256 / SHA-256 签名，两者分别以 Base64 保存。已安装的两端使用内置公钥验证签名，核对产品名、版本及平台文件的 SHA-256。发布附件只从固定仓库按版本构造下载地址。Windows 还会校验解压后的 Peek.exe。Mac 检查应用标识、最低系统和代码签名。更新签名与 Apple 公证、Windows 代码签名分别管理。

妥善保管并离线备份签名私钥，限制文件权限为 0600。仓库只包含 `UpdatePublicKey.txt`。私钥遗失时，已经安装的客户端无法自动接受新密钥签发的更新，用户需手动安装带新公钥的版本。
