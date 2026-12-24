# 安全报告

请通过 [GitHub 私密漏洞报告](https://github.com/sadinrain/JianZhang/security/advisories/new) 联系维护者。若入口暂时不可用，可在 Issues 中仅请求开启私密报告渠道，请勿公开漏洞细节。

请提供应用版本、Android 版本、影响范围、使用虚构数据的复现步骤和预期行为。请勿提交真实账单、完整备份、PIN、密码、签名密钥或访问令牌。维护者会优先核对最新正式版，确认影响后通过修复版本和安全公告说明应对方式。

## 安装包核验

从[官方 Releases](https://github.com/sadinrain/JianZhang/releases) 下载 APK 和同名校验文件。文件摘要随版本变化，正式签名证书指纹应与 [README](README.md) 中的值一致。

在下载目录使用 PowerShell 和 Android SDK Build Tools 核对，例如：

```powershell
$apk = 'JianZhang-v1.0.3-arm64-v8a.apk'
if ((Get-FileHash $apk).Hash -ne ((Get-Content "$apk.sha256" -Raw) -split '\s+')[0]) {
    throw 'APK SHA-256 mismatch'
}
apksigner verify --verbose --print-certs $apk
```

若校验失败、证书不符或系统提示签名冲突，请停止安装，保留原应用及本地数据，并记录下载地址和版本。
