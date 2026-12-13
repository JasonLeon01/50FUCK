# 构建与发布

向任意分支推送未带发布标签的提交后，打开 **Actions → Package 50FUCK (All) → 对应提交 → Artifacts**，即可下载 Windows x64、macOS Apple Silicon、WebGL 三个游戏包和 Windows Standalone 可编辑工程包。四个产物保留 7 天。WebGL 构建关闭虚拟摇杆。

## Windows 可编辑工程包

需要单独构建可编辑工程包时，可在 **Actions → Windows Standalone → Run workflow** 手动运行。

从该次运行的 **Artifacts** 下载 `50FUCK-standalone-windows-x64-<提交 SHA>-<尝试次数>`，完整解压后运行根目录的 `Main.exe`。也可以用 Ludork 打开 `Main.proj` 继续编辑。产物保留 7 天。

工作流从 [Ludork](https://github.com/JasonLeon01/Ludork/actions/workflows/export-package.yml) 的同一次成功导出中获取 Windows BuildTools 和 Source 模板，校验 SHA-256 后只从源码模板提取 `Engine/ThirdParty`。找不到有效产物时，在 Ludork 的 `main` 上运行 **Export Package** 后重试。若默认令牌无法跨仓库下载，在本仓库配置 Actions secret `LUDORK_ACTIONS_TOKEN`，只需给它对 Ludork 仓库的 **Actions → Read-only** 权限。

所有客户端构建先用 `ludork-pack content validate-blueprints` 检查蓝图编译结果，再用 `ludork-assets ui-assets generate` 生成 UI。可编辑工程包使用 `ludork-pack standalone-pack`。修改蓝图、公共函数、通用数据成员图或中文工作簿后，请用匹配版本的 Ludork 执行完整 Export，提交含 `compiledContent` 的 JSON 和更新的枚举、工作簿、`Scripts/Source/Locale/zh_CN.lua` 等已跟踪文件。

## 发布版本

推送匹配 `v*` 的标签（例如 `v1.2.0`）时，CI 构建三个游戏包，将 WebGL 同步到服务器的 `ff/`，同步成功后发布 GitHub Release。Release 附件为 Windows x64、macOS Apple Silicon 和 WebGL 三个 ZIP。手动运行 **Package 50FUCK (All)** 仅生成 Actions 产物。

同一提交的分支和发布标签一起推送时，分支运行检测到指向该提交的远端发布标签后跳过全部构建，由标签运行完成发布。例如本地已创建 `v1.2.0` 时，可用 `git push --atomic origin main refs/tags/v1.2.0` 一次推送两者。

macOS 的签名与公证沿用 XXMT1 的仓库 secrets，包括 `APPLE_TEAM_ID`、`MACOS_SIGNING_CERTIFICATE`、`MACOS_SIGNING_CERTIFICATE_PASSWORD`、`APP_STORE_CONNECT_PRIVATE_KEY`、`APP_STORE_CONNECT_KEY_ID`、`APP_STORE_CONNECT_ISSUER_ID`。证书与私钥使用相同的 Base64 格式。

WebGL 发布使用 `webgl` 环境的 `WEBGL_SSH_TARGET`、`WEBGL_SSH_KEY` 和 `WEBGL_KNOWN_HOSTS`。`WEBGL_SSH_TARGET` 填 `user@host:ff/`。工作流先上传带哈希的资源，最后替换 `ff/index.html`。
