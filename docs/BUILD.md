# 构建与发布

## 本地开发

使用 Flutter 3.50.4 / Dart 3.14.4、JDK 17、Android SDK 36、NDK 28.2.13676358、Gradle Wrapper 9.5.0。安装 SDK 平台 35、36 和 Build Tools 36.0.0。首次下载工具和依赖需要联网。Linux 运行数据库测试时需可加载的 libsqlite3.so，在 Ubuntu 上可安装 libsqlite3-dev。

```shell
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --debug --no-pub
```

调试包使用 Android 调试证书，建议在模拟器或单独的测试设备上运行。不要为安装调试包而删除日常使用的正式版。对外分发的版本应遵循 [GPL 第 3 版](../LICENSE)及第三方许可，使用自己的签名，并避免与官方安装包混淆。

## 代码与测试

从 v1.0.4 开始，pubspec.yaml 的 sqlite3 构建钩子选择 SQLite3MultipleCiphers。请保留此配置。运行时要求 ChaCha20 加密支持，发布检查要求 ARM64 的 libsqlite3mc.so。Android Keystore 生成的包装密钥不会进入 APK 或 GitHub Secrets。

旧库迁移在 Drift 打开前执行。合并已提交的 WAL 后，使用共享的 v1 表结构将七张表及 rowid 复制到加密临时库，重新解锁，执行完整性、外键和双向差集检查，再在同一目录替换。逻辑表结构版本仍为 1。回归测试见 `test/encrypted_storage_test.dart`。

- `lib/models.dart` 处理金额、分录、余额与统计。`lib/database.dart` 通过 Drift 和 SQLite 管理事务及持久化。`lib/controller.dart` 协调账本和界面状态。
- `lib/files.dart` 负责表格、备份和 PIN。`android/app/src/main/kotlin` 下的文件桥接调用 Android 系统文件选择器。
- `test/` 覆盖数据库、分录、导出、备份、PIN 与记账界面。生成演示截图时设置 PREVIEW_FONT、PREVIEW_ICONS 和 PREVIEW_DIR，运行 `flutter test tool/render_test.dart`。脚本仅使用虚构数据和内存数据库。

## 独立构建发行包

若自行构建修改版，使用自己的 JKS 和证书。当前 Gradle 配置使用别名 `jianzhang`，密钥库与私钥共用密码。将 `jianzhang-release.jks` 和仅含密码的 `release-password.txt` 放在仓库外的受限目录，用 JIANZHANG_SIGNING_DIR 指向该目录。默认目录是用户主目录下的 `.android/jianzhang/`。请仅在自己的分支中将 Gradle 和校验脚本里的指纹改为自己证书的 SHA-256。

```shell
flutter build apk --release --no-pub --target-platform android-arm64 --no-tree-shake-icons
```

产物位于 `build/app/outputs/flutter-apk/app-release.apk`。正式签名文件缺失或证书不匹配时停止构建。请将 JKS 和密码分开备份，换机后先执行 `cd android` 和 `./gradlew :app:checkReleaseCertificate`（Windows 使用 `.\gradlew.bat`）核验证书。

## 官方发布流程

仅原仓库所有者可触发签名构建。工作流固定仓库 ID 和账号 ID，检查提交已进入 main，签名任务使用受限的 `android-signing` 环境。普通 PR 和 Fork 不会触发官方发布。main 禁止强推和删除，v* 标签创建后禁止移动或删除。

1. 审查工作流、构建脚本和依赖。发布应用更新时递增 pubspec.yaml 的 versionCode，更新版本号、设置页和 [CHANGELOG](../CHANGELOG.md)，将提交推送到 main。
2. 选择 Actions → Android release → Run workflow → main 验证签名构建。这个入口不发布 Release，测试产物保留三天。
3. 确认 main 上提交正确，为它创建并推送 `vX.Y.Z` 标签。标签必须匹配 pubspec.yaml，不含加号和构建号。不要重复推送旧标签。
4. 自动流程完成测试、签名、权限和架构检查后，发布任务通过内置 GITHUB_TOKEN 上传 APK 与 SHA-256 文件。请复核 Release 附件、证书和真机覆盖安装。

### 维护签名环境

在 Settings → Environments → android-signing 中仅允许分支 main 和标签 v*。凭据以环境 Secrets 保存。JIANZHANG_KEYSTORE_BASE64 是 JKS 的单行 Base64，JIANZHANG_KEYSTORE_PASSWORD 是密码。Base64 可以直接还原，禁止写入日志、仓库和附件。

需要更新时，在可信的 Windows 维护环境中登录 GitHub CLI 并运行 `pwsh -File tool/set_release_secrets.ps1`。脚本会检查仓库身份、管理员权限和环境规则，从默认目录读取两个文件，更新环境 Secrets。不要将这两项另存为全仓库 Secrets。
