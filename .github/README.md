# 构建与发布

向任意分支推送未带发布标签的提交后，打开 **Actions → Package 50FUCK (All) → 对应提交 → Artifacts**，即可下载 Windows x64、macOS Apple Silicon、WebGL 三个游戏包、Windows Standalone 可编辑工程包和服务端部署包。五个产物保留 7 天。WebGL 构建关闭虚拟摇杆。

## 玩家包资源清理

Windows、macOS 和 WebGL 工作流在打包前核对 [官方资源清理扫描结果](../Tools/ResourceCleanup/exclusions.json)，通过 `LUDORK_PACK_EXCLUDED_FILES` 让 Ludork 在打包副本中剔除文件，再编译 Lua、加密数据或归档。源码、可编辑 Standalone 工程和服务端包不执行这一步。CI 的 BuildTools 不包含编辑器扫描器，因此使用仓库中已复核的清单。输入或清单变化后，CI 会警告并保留所有资源，直到重新扫描。

在 Ludork 的「插件 → 资源清理」中维护[追加保留路径](../EditorCache/ResourceCleanupKeep.list)。运行时按编号加载的动画、拼接的装备图标、路线音效和动态生成的塔内事件都需要保护。只保存保留清单，无需移到回收站。

修改游戏资源或代码后，先执行项目 Export。使用与工程匹配、已完成 Debug 构建的 Ludork 源码目录和 .NET 9 SDK，在本项目根目录重新扫描并检查差异。

```sh
python3 Tools/ResourceCleanup/cleanup.py --refresh /path/to/Ludork
git diff -- Tools/ResourceCleanup/exclusions.json
```

若编辑器在其他位置，追加 `--editor /path/to/Ludork.dll`。检查新增排除项，补齐动态引用后重扫，将保留清单和扫描结果随游戏改动一起提交。直接使用命令行打包时，在同一终端先执行 `export LUDORK_PACK_EXCLUDED_FILES="$(python3 Tools/ResourceCleanup/cleanup.py)"`。编辑器内的打包按钮不会读取此环境变量。

## 联网配置与服务端包

开发时安装 Node.js 24 或更高版本和 npm。Ludork 的 Play 通过 `IncludeServer` 和 `RunLocalServer` 自动启动本地服务。也可在 `Server` 目录运行 `node tools/project.mjs local 50FUCK`，保持标准输入打开，等待 `LUDORK_SERVER_READY`。调试客户端连接 `http://127.0.0.1:6666`，管理页面位于 [本机 3333 端口](http://127.0.0.1:3333/)，本地登录时两个字段留空。

客户端与服务端共用的纯 Lua 文件放在 `Scripts/Common`。仓库跟踪相对软链接 `Server/lua/Common → ../../Scripts/Common`，构建时会校验链接和目标。Windows 检出时需启用 `core.symlinks=true` 并具备创建软链接的权限。服务端包会复制实际 Lua 文件。不要把密钥或服务端私有逻辑放入 Common。

在仓库的 Actions Secrets 中配置以下值。任一构建缺少所需配置时都会失败。

| Secret | 用途 |
| --- | --- |
| `LUDORK_SERVER_URL` | 客户端访问的游戏地址，例如 `https://game.example.com`。直连时可指定端口，例如 `http://host:7100`。不加项目名或 API 路径。 |
| `LUDORK_SERVER_PORT` | 服务端游戏端口，处理 HTTP 健康检查和 WebSocket 留言请求。 |
| `LUDORK_SERVER_MANAGEMENT_PORT` | 本项目独立的管理站端口，直接从根地址登录。 |
| `LUDORK_SERVER_KEY` | 客户端连接和服务端包使用的同一项目密钥，使用不含空格的可见 ASCII 字符。 |
| `LUDORK_SERVER_PASSWORD` | 仅供服务端包设置后台管理密码。请使用独立的高强度密码。 |

两个端口都填 1 到 65535 之间的十进制整数，必须不同且可用。端口在打包时写入 `config/project.json`，部署、重启及回滚均读取各自包内的配置。服务器上的每个项目使用独立的目录、数据和一对端口。修改 Secrets 后需要重新打包。

URL 和项目密钥会编入 Windows、macOS、WebGL 和可编辑工程的运行时。任何持有客户端的人都可能提取它们，玩家身份需要独立验证。更改连接配置后请重新构建客户端。

全平台工作流会并行生成服务端包。也可在 **Actions → Package 50FUCK Server → Run workflow** 单独运行。从 Actions 产物解压得到 `50FUCK-Server-<版本>.tar.gz`，版本取自 `Main.proj` 的 `packaging.version`。解开 tar 包后，在 `LudorkServer` 内执行 `npm ci --omit=dev`，然后运行 `sh start.sh` 或 Windows 的 `start.bat`。包内已有项目脚本和凭据哈希。部署到独立目录，更新前备份并保留生产数据。更多操作见 [Server 部署说明](../Server/README.md)。

### 服务端自动部署

只有推送 `v*` 标签才会触发部署。服务端包构建成功后，CI 立即取回本次构建的产物，通过 SSH 更新服务端。分支构建、手动运行全平台工作流和手动打包服务端都只生成产物。服务端包保留 7 天，不加入 GitHub Release。

在 `webgl` 环境配置 `WEBGL_SSH_TARGET_SERVER`，格式为 `user@host:directory`，末尾可加 `/`。冒号后的名称指定 SSH 用户家目录下的独立目录，只允许单层目录名。复用 `WEBGL_SSH_KEY` 和 `WEBGL_KNOWN_HOSTS`。账号须能通过非交互 SSH 执行 Node.js 24+、npm、tar、mktemp 和 ps，并能在会话结束后保留后台进程。部署脚本会将远端用户的 `$HOME/.local/bin` 加入 `PATH` 首位，并在解包前输出 Node.js 和 npm 版本。

CI 在临时目录解包并安装生产依赖。首次部署创建目标目录，直接在其中启动 `node tools/start.mjs`。更新时通过 `data/.server.lock` 确认服务进程，在停服前检查新端口是否可用。检查通过后正常停服，原位保留整个 `data/`，替换其余内容（包括配置、脚本、日志和隐藏文件）。已有的非空目录应只存放本项目的解包内容或 `data/`。请勿将站点目录、软链接或多项目共享目录设为目标。

启动后检查游戏服务和管理页面。检查失败时 CI 恢复旧文件并重新启动原先运行的服务，阻止 WebGL 和 Release 发布。运行日志在部署目录的 `server.log`，启动失败日志在家目录的 `.<目录名>.failed.log`。如果异常中断留下 `.<目录名>.previous`，检查服务和备份后再重试。

域名和 TLS 由服务器配置。假设两个端口分别为 `7100` 和 `7101`，将游戏域名的 `/api/v1/health` 和 `/api/v1/net` 转发到 `127.0.0.1:7100`，保留原始路径并支持 WebSocket 升级。管理站从 `http://主机:7101/` 打开。修改游戏端口后要相应更新反向代理，公网域名保持不变时无需修改客户端地址。部署脚本不设置开机自启。

## Windows 可编辑工程包

需要单独构建可编辑工程包时，可在 **Actions → Windows Standalone → Run workflow** 手动运行。

从该次运行的 **Artifacts** 下载 `50FUCK-standalone-windows-x64-<提交 SHA>-<尝试次数>`，完整解压后运行根目录的 `Main.exe`。也可以用 Ludork 打开 `Main.proj` 继续编辑。产物保留 7 天。

工作流从 [Ludork](https://github.com/JasonLeon01/Ludork/actions/workflows/export-package.yml) 的同一次成功导出中获取 Windows BuildTools 和 Source 模板，校验 SHA-256 后只从源码模板提取 `Engine/ThirdParty`。找不到有效产物时，在 Ludork 的 `main` 上运行 **Export Package** 后重试。若默认令牌无法跨仓库下载，在本仓库配置 Actions secret `LUDORK_ACTIONS_TOKEN`，只需给它对 Ludork 仓库的 **Actions → Read-only** 权限。

所有客户端构建先用 `ludork-pack content validate-exports` 检查蓝图和材质编译结果，再用 `ludork-assets ui-assets generate` 生成 UI。可编辑工程包使用 `ludork-pack standalone-pack`。修改蓝图、公共函数、通用数据成员图、材质或中文工作簿后，请用匹配版本的 Ludork 执行完整 Export，提交 `Data/DefaultMaterial.json`、其他含 `compiledContent` 的 JSON 和更新的枚举、工作簿、`Scripts/Source/Locale/zh_CN.lua` 等已跟踪文件。

## 魔塔广场 WebGL 入口

WebGL 工作流通过 Ludork 的 `--enable-h5mota-api` 生成入口。使用编辑器时，在每次打包 WebGL 时勾选启用 h5mota API。使用命令行时，先执行项目 Export，再运行以下命令。

```sh
ludork-pack web-pack --check --enable-h5mota-api .
ludork-pack web-pack --enable-h5mota-api --dev --compile-lua . dist
```

将生成目录中的 `index.html`、`main.js`、带哈希的资源和 `project/` 一起放在压缩包根目录。`RegionDict.lua` 包含 51 层，序章单独加载。正式包的开局和成绩请求会发往魔塔广场，本地测试时请拦截这些请求。

`Scripts/Entry.lua` 的 `APP_NAME` 对应广场登记名 `51_FUCK`。存档、历史记录和访客信息继续使用 `50FUCK` 目录。新设置缺失时从旧目录导入。浏览器存档限同一浏览器配置和同源站点。桌面包与未启用接口的 WebGL 包保留游戏结局，跳过广场上报。

## 发布版本

推送匹配 `v*` 的标签（例如 `v1.2.0`）时，CI 并行构建服务端与三个游戏包。服务端部署成功且三个游戏包均已构建后，CI 将 WebGL 同步到服务器的 `ff/`，同步成功后发布 GitHub Release。Release 附件为 Windows x64、macOS Apple Silicon 和 WebGL 三个 ZIP。手动运行 **Package 50FUCK (All)** 仅生成 Actions 产物。

同一提交的分支和发布标签一起推送时，分支运行检测到指向该提交的远端发布标签后跳过全部构建，由标签运行完成发布。例如本地已创建 `v1.2.0` 时，可用 `git push --atomic origin main refs/tags/v1.2.0` 一次推送两者。

macOS 的签名与公证沿用 XXMT1 的仓库 secrets，包括 `APPLE_TEAM_ID`、`MACOS_SIGNING_CERTIFICATE`、`MACOS_SIGNING_CERTIFICATE_PASSWORD`、`APP_STORE_CONNECT_PRIVATE_KEY`、`APP_STORE_CONNECT_KEY_ID`、`APP_STORE_CONNECT_ISSUER_ID`。证书与私钥使用相同的 Base64 格式。

WebGL 发布使用 `webgl` 环境的 `WEBGL_SSH_TARGET`、`WEBGL_SSH_KEY` 和 `WEBGL_KNOWN_HOSTS`。`WEBGL_SSH_TARGET` 填 `user@host:ff/`。工作流先上传 `main.js` 和带哈希的资源，最后替换 `ff/index.html`。
