# Android 正式签名配置说明

状态（2026-12-30，Round14 功能冻结后的发布准备）：**配置入口已准备，真实 keystore 生成、正式签名构建与真机安装均尚未执行**。仓库中不包含任何正式 keystore、`key.properties` 或真实密码。本配置已通过 GitHub Actions run `52748007451` 的 Android Release APK job 编译验证（无 `key.properties` 的 CI 环境回退 debug 签名并构建成功）；该结果只证明配置可编译与回退路径可用，不代表正式签名验收。

## 配置机制

`android/app/build.gradle.kts` 在配置阶段读取 `android/key.properties`（与 `android/` 目录同级）：

- 文件存在且 `storeFile`、`storePassword`、`keyAlias`、`keyPassword` 四个属性齐全时，创建名为 `release` 的 `signingConfig`，release 构建使用该配置。
- 文件不存在时，release 构建回退到 debug 签名，并输出一条 Gradle 警告：`This build is NOT a production-signed release.`
- 文件存在但任一属性缺失或为空时，Gradle 直接失败并指出缺失的属性，不会静默回退到 debug 签名。
- `storeFile` 可以写绝对路径，也可以写相对于 `android/` 目录的路径。

`android/key.properties`、`*.jks`、`*.keystore` 已被 `.gitignore` 与 `android/.gitignore` 忽略；`android/key.properties.example` 仅含占位值，可以提交。

## 生成 keystore

在仓库之外的安全目录生成（需要 JDK 17 的 `keytool`；本仓库 CI 使用 Java 17）：

```bash
mkdir -p ~/keys
keytool -genkeypair -v \
  -keystore ~/keys/countdown-days-upload.jks \
  -alias upload \
  -keyalg RSA -keysize 2048 -validity 10000
```

按提示设置密码与证书信息。不要把 keystore 放在仓库目录内，也不要提交到任何 Git 远端。

## 配置 `android/key.properties`

```bash
cp android/key.properties.example android/key.properties
```

编辑 `android/key.properties`，填入真实值：

```properties
storeFile=/home/<user>/keys/countdown-days-upload.jks
storePassword=<keystore 密码>
keyAlias=upload
keyPassword=<key 密码>
```

确认 Git 忽略该文件：

```bash
git check-ignore -v android/key.properties
# 预期输出：android/.gitignore:12:key.properties	android/key.properties
git status --short
# 预期看不到 android/key.properties 与 keystore 文件
```

## 构建正式签名的 APK / AAB

```bash
flutter build apk --release
flutter build appbundle --release
```

产物位置：

- APK：`build/app/outputs/flutter-apk/app-release.apk`
- AAB：`build/app/outputs/bundle/release/app-release.aab`

若配置了 `android/key.properties`，Gradle 输出中不应再出现 `falling back to debug signing` 警告。

## 校验签名

```bash
# Android SDK build-tools 中的 apksigner
apksigner verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk

# 或使用 JDK 自带工具查看证书
keytool -printcert -jarfile build/app/outputs/flutter-apk/app-release.apk
```

验收标准：

- `apksigner` 输出 `Verified using v1/v2/v3 scheme: true`（至少 v2 为 true，具体取决于构建配置）。
- 证书 DN 不是 `CN=Android Debug, O=Android, C=US`，且 SHA-256 指纹与本项目 keystore 一致。
- 在至少一台 Android 真机/模拟器上安装该 APK，确认能覆盖安装旧版本（同一 `applicationId` 且签名一致）并启动。

## 密钥备份与流失风险

- 将 keystore 文件、`storePassword`、`keyAlias`、`keyPassword` 分开备份到受控的密码管理器/离线介质，不要只留在单台电脑。
- 使用同一 `applicationId` 发布后，后续更新必须使用同一签名密钥；keystore 丢失或密码遗忘会导致无法升级已安装用户，只能更换包名重新发布。
- 不要把密码写进 `--dart-define`、源码、CI 日志或文档。

## 与 CI 的关系

GitHub Actions 的 Android job 在没有 `android/key.properties` 的环境中运行，因此会走 debug 签名回退。CI 成功只能说明 **Release APK 可构建**，该 artifact **不是正式签名发布包**。若未来要在 CI 中正式签名，应通过 GitHub Actions Secrets 注入 keystore（Base64）与四个属性，在 job 内临时还原 `key.properties`，并在结束后删除；当前工作流尚未配置这些 Secrets。

## 当前未完成项

- [ ] 生成真实 keystore 并妥善备份（需发布负责人执行，本机环境不代生成）。
- [ ] 在本地或受控构建机执行正式签名 APK/AAB 构建。
- [ ] 用 `apksigner`/`keytool` 校验证书指纹。
- [ ] Android 真机/模拟器安装与覆盖升级验证。
- [ ] 如需 CI 正式签名，配置 GitHub Actions Secrets 并复核工作流。
