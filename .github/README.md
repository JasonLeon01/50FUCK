# Windows Standalone

每次推送分支或标签，GitHub Actions 为该次推送的最新提交构建一个 x64 Release 包。也可在 **Actions → Windows Standalone → Run workflow** 手动构建。不同推送的构建互不取消。

从该次运行的 **Artifacts** 下载 `50FUCK-standalone-windows-x64-<提交 SHA>-<尝试次数>`，完整解压后运行根目录的 `Main.exe`。也可以用 Ludork 打开 `Main.proj` 继续编辑。产物保留 7 天。

工作流从 [Ludork](https://github.com/JasonLeon01/Ludork/actions/workflows/export-package.yml) 的同一次成功导出中获取 Windows BuildTools 和 Source 模板，校验 SHA-256 后只从源码模板提取 `Engine/ThirdParty`。找不到有效产物时，在 Ludork 的 `main` 上运行 **Export Package** 后重试。若默认令牌无法跨仓库下载，在本仓库配置 Actions secret `LUDORK_ACTIONS_TOKEN`，只需给它对 Ludork 仓库的 **Actions → Read-only** 权限。

CI 用 `ludork-assets ui-assets generate` 生成 UI，再调用 `ludork-pack standalone-pack`。修改中文工作簿后，请用 Ludork 官方 Locale Tools 导出，并把 `Scripts/Source/Locale/zh_CN.lua` 和工作簿一起提交。

## 发布版本

推送 `v*` 标签或发布 GitHub Release 会构建 Windows x64、macOS Apple Silicon 和 WebGL。三个 ZIP 会附加到同一标签的 Release。手动运行 **Package 50FUCK (All)** 可以单独检查构建产物。

macOS 的签名与公证沿用 XXMT1 的仓库 secrets，包括 `APPLE_TEAM_ID`、`MACOS_SIGNING_CERTIFICATE`、`MACOS_SIGNING_CERTIFICATE_PASSWORD`、`APP_STORE_CONNECT_PRIVATE_KEY`、`APP_STORE_CONNECT_KEY_ID`、`APP_STORE_CONNECT_ISSUER_ID`。证书与私钥使用相同的 Base64 格式。

WebGL 发布使用 `webgl` 环境的 `WEBGL_SSH_TARGET`、`WEBGL_SSH_KEY` 和 `WEBGL_KNOWN_HOSTS`。`WEBGL_SSH_TARGET` 填 `user@host:ff/`。工作流先上传带哈希的资源，最后替换 `ff/index.html`。
