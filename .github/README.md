# Windows Standalone

每次推送分支或标签，GitHub Actions 为该次推送的最新提交构建一个 x64 Release 包。也可在 **Actions → Windows Standalone → Run workflow** 手动构建。不同推送的构建互不取消。

从该次运行的 **Artifacts** 下载 `50FUCK-standalone-windows-x64-<提交 SHA>-<尝试次数>`，完整解压后运行根目录的 `Main.exe`。也可以用 Ludork 打开 `Main.proj` 继续编辑。产物保留 7 天。

工作流从 [Ludork](https://github.com/JasonLeon01/Ludork/actions/workflows/export-package.yml) 的同一次成功导出中获取 Windows BuildTools 和 `game-source.zip`，校验 SHA-256 后只从源码模板提取 `Engine/ThirdParty`。找不到有效产物时，在 Ludork 的 `main` 上运行 **Export Package** 后重试。若默认令牌无法跨仓库下载，在本仓库配置 Actions secret `LUDORK_ACTIONS_TOKEN`，只需给它对 Ludork 仓库的 **Actions → Read-only** 权限。

CI 用 `ludork-assets ui-assets generate` 生成 UI，再调用 `ludork-pack standalone-pack`。修改中文工作簿后，请用 Ludork 官方 Locale Tools 导出，并把 `Scripts/Source/Locale/zh_CN.lua` 和工作簿一起提交。
