# 简账 · 私人财务日记
全新 Flutter / Dart 项目；不是对之前工程的修改。应用 ID `com.jianzhang.ledger`，Android 最低 API 26。界面以奶白、墨绿色及分类色块为视觉系统，支持深色模式及跟随系统。

## 变更记录
### 1.0.3+4
- 新增 GitHub Actions 正式签名构建、APK 校验和标签发布，保留原签名与数据库。

### 1.0.2+3
- Release 改用独立的正式签名，构建时核对证书指纹。此前调试签名版不能直接覆盖升级。已有数据的用户请先完成本地备份并验证可恢复性。

### 1.0.1+2
- 单独构建 ARM64 时，仅打包对应架构的原生库。
- 加密备份拒绝空密码，避免意外生成明文文件。旧版 JSON 和加密备份仍可读取。若曾用空密码保存，请将旧文件按明文处理并重新加密备份。
- 脱敏 CSV 仅保留日期、类型、分类、金额（元）和币种五列。普通 CSV 和 XLSX 仍为八列。

## 构建
本次使用 Flutter 3.50.4 / Dart 3.14.4、JDK 17、Android SDK 36、NDK 28.2.13676358、Gradle 9.5.0。首次下载工具及依赖需要联网；运行时不需要网络。
```shell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64 --no-tree-shake-icons
```
APK 位于 `build/app/outputs/flutter-apk/app-release.apk`。开发调试请使用 Debug 构建。发布版使用专用签名，缺少签名文件时停止构建。

## 发布签名与恢复
Gradle 默认读取用户主目录下的 `.android/jianzhang/`，也可用环境变量 `JIANZHANG_SIGNING_DIR` 指向私有目录。仅在受信任的发布环境中放置这两个文件。

- `jianzhang-release.jks` 是 JKS 格式的签名密钥库，别名为 `jianzhang`。保留两份独立的离线副本。
- `release-password.txt` 是单行明文密码，密钥库和私钥共用该密码。把内容另存到密码管理器中，和密钥库副本分开保管。两个文件均不得上传仓库、发布附件或构建日志。
- 换机时从备份还原这两个文件并限制目录访问权限。执行 `android/gradlew.bat -p android :app:checkReleaseCertificate` 校验证书，再构建并用 `apksigner verify --print-certs` 复核 APK。不要重新生成密钥。签名备份不包含用户账单。

正式证书 SHA-256 为 `1cddcef688e6fae4378eeed0e387dd735426030f38920b9378f3c0d8ee1ebb0b`。

## GitHub Releases
私有仓库 `sadinrain/JianZhang` 的 Actions → Android release → Run workflow（选择 main）仅验证构建，产物保留三天，不会发布。正式发布由首次推送形如 `v1.0.3` 的标签触发。版本号必须与 pubspec.yaml 一致，标签不带加号和构建号。

1. 每次递增 pubspec.yaml 中的版本和 versionCode，更新 lib/settings.dart 的版本显示及本页变更记录，提交并推送到 main。
2. 确认提交内容和版本无误后执行以下命令（示例为首个版本）。

```shell
git tag -a v1.0.3 -m "简账 1.0.3"
git push origin v1.0.3
```

3. 工作流执行分析、测试、签名、验签和权限检查，生成 ARM64 APK 和 SHA-256 文件。发布任务单独使用内置 GITHUB_TOKEN，无需个人令牌。失败后优先在 Actions 重跑原任务，避免移动既有标签。私有仓库的 Release 仅对有读取权限的用户可见。

在 Settings → Secrets and variables → Actions 中维护仓库 Secrets。已有正式签名文件的 Windows 电脑登录 GitHub CLI 后可执行 `pwsh -File tool/set_release_secrets.ps1`，将密钥库的单行 Base64 写入 `JIANZHANG_KEYSTORE_BASE64`，原始密码写入 `JIANZHANG_KEYSTORE_PASSWORD`。脚本只接受指定私有仓库，重复执行会更新两项值。Base64 只是编码，请勿打印、提交或粘贴到聊天。保留独立离线备份，GitHub 不提供明文取回。

只有受信任的维护者应具备写权限。审核工作流、构建脚本及依赖后再打标签。多人协作时建议限制 main 和 v* 标签的写入，并在套餐支持时使用带审批的发布环境。

## 核心功能
- 流水：按月、日期、关键字、交易类型查看；新增、编辑、删除账单。
- 记账：独立数字键盘，分类图标，支出、收入、转账、退款以及连续记账；金额整数分存储。退款关联原支出，不允许超额退款。
- 洞察：周、月、年、自定义日期；收支、结余、日均开销、月预算、累计曲线、分类环图、大额支出排行。跨期退款可使某分类净支出为负，此时该分类不计入环图正支出比例。
- 资产：账户净余额、资产负债汇总；银行卡、钱包、现金、信用卡等可设置初始余额。信用卡欠款用负数初始余额记录；还款选择转账。归档账户仍保留历史记录及余额。
- 账本：切换、新建或重命名多账本，账户和分类用稳定 ID，支持修改名称、图标、分类排序、归档。
- 导出：当前账本的 CSV / XLSX（任选时间范围），脱敏 CSV 移除账户及备注；日期、金额、分类等仍可能敏感。
- 备份：所有账本、交易、账户、分类和预算的 JSON 完整备份；可选 AES-256-GCM + PBKDF2 密码加密。恢复先预览和确认，再以数据库事务覆盖；主题、当前账本选择及 PIN 不随数据备份迁移。
- 隐私：不调用网络、不集成广告或遥测 SDK、不注册。系统文件选择器由用户选择本地文件（若选第三方云盘，则由该提供方管理同步）。本地 PIN 应用锁仅为界面访问控制，不等同于数据库文件加密。

## 数据模型
SQLite（Drift NativeDatabase）使用 books/accounts/categories/entries/postings/budgets/prefs。每笔流水的分录借贷总和必须为零，开账、转账和退款按业务规则独立处理。所有数据库主键稳定，事务内保存分录和流水。首次打开仅建立空账本、零余额账户与默认分类，不写入模拟账单。

## 测试
`flutter test` 包含真正的 SQLite 数据层测试、备份、出表、PIN、手机尺寸 Widget 记账及导航测试。Linux 需要可加载的 libsqlite3.so（安装 sqlite3 开发包或将系统 libsqlite3.so.0 链接到测试专用库目录）。Android 包通过 sqlite3_flutter_libs 携带原生 SQLite。
`tool/render_test.dart` 用纯虚构记录渲染四个实际 Flutter 界面，独立运行，不会改变用户数据；通过 PREVIEW_FONT、PREVIEW_ICONS 和 PREVIEW_DIR 指定主机字体及截图路径。

## 当前限制
没有网络自动导入、银行同步或多币种换算。PIN 仅界面访问控制。安装后请用测试账单验证文件选择器及设备系统兼容性，定期备份，不应将测试版作为唯一的账单存储位置。
