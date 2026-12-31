# 安全策略

## 支持的版本

| 版本 | 接受安全更新 |
|---|---|
| 0.1.x（主分支最新提交） | 是 |
| 更早版本 / 旧二进制 | 否，请先升级 |

## 报告漏洞

请**不要**通过公开 Issue 披露安全问题。

**渠道状态（2026-12-31 复核，仍为未启用；首次核验 2026-12-26）**：本仓库的 GitHub 私密漏洞报告（Private vulnerability reporting）**当前未启用**（GitHub API `GET /repos/hailingudhhd-arch/countdown_days/private-vulnerability-reporting` 返回 `{"enabled":false}`）。维护者应在对外发布前于仓库 `Settings → Code security → Private vulnerability reporting` 中启用，启用后再使用下面的 GitHub 私密渠道。

- **启用后**：请通过 GitHub 仓库的 **Security → Report a vulnerability** 私下提交。
- **启用前**：请通过仓库拥有者在 GitHub 主页公开所列的联系方式私下联系；如果找不到可用联系方式，可以提交一个**不包含任何漏洞细节**的 Issue，仅请维护者提供私下报告渠道。不要在公开 Issue 中粘贴复现步骤、利用代码、受影响数据或敏感截图。

报告内容建议包括：

- 受影响的版本或提交哈希；
- 操作系统与运行环境；
- 复现步骤或概念验证；
- 可能的影响范围与建议修复方向。

收到报告后会在 7 天内确认，并在修复发布后公开致谢（如你同意）。

## 范围

- 倒数事件本地 JSON 存储的读取、写入、恢复路径；
- 自定义封面与音频导入的文件处理；
- Windows 安装包与构建脚本；
- 依赖与 GitHub Actions 配置。

## 不在范围内

- 需要本机已登录账号或物理接触设备的攻击；
- 第三方系统组件自身的漏洞，请联系对应上游；
- 用户导入的未授权音频/图片素材版权问题。

## 维护者发布前检查

完整发布前检查见 [docs/RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) 第 7 节与第 10 节；在私密漏洞报告启用并把状态更新到本文件之前，不应将正式 Release 标记为已完成发布准备。