# Luma-X

一款基于 **Flutter + mihomo (Clash.Meta)** 打造的跨平台代理客户端（优先面向 **iOS**，支持 **Windows 桌面端本地全流程联调**），交互体验参考 **Clash Mi**，并内置**轻量级 Loon 插件（`.plugin` / `.lpx`）引擎**。

## 当前已实现能力

- **轻量级 Loon 插件引擎 (`lib/loon/`)**
  - 解析 `.plugin` / `.lpx` 元数据（`#!name`、`#!desc`、`#!author`、`#!tag` 等）与 `[Argument]`（`switch` / `select` / `input`）
  - 模板参数替换（`{{{key}}}`）与 Loon `[Rule]` → mihomo 规则转译（含 `DEST-PORT` → `DST-PORT`、`AND`/`OR`/`NOT`、`REJECT-*` 归一化）
  - 兼容报告（清晰列出跳过的 `[Rewrite]` / `[MITM]` / `[Script]` 条目）与 YAML 融合器（前置注入 + iOS 低内存覆写）
- **跨平台内核服务与 Mihomo API 客户端 (`lib/core/`)**
  - **Windows Mihomo 驱动**：自动探测本地 `mihomo.exe`，写入合并后的 `runtime.yaml` 并通过 `127.0.0.1:9090` REST/WebSocket 获取流量、内存、节点延迟与策略切换
  - **Mock 预览模式**：未放置 `mihomo.exe` 时自动回退，立即可体验全部 UI、测速与 Loon 插件配置融合
- **Clash Mi 风格自适应 UI (`lib/features/`)**
  - 宽屏（Windows）自动切换左侧 `NavigationRail`，窄屏（iOS）自动切换底部 `NavigationBar`
  - 首页（连接开关、代理模式、实时速率、iOS 50MB 内存监控）、节点测速与切换、订阅导入、Loon 插件中心（含动态参数表单、策略组映射、规则预览）、设置页（`runtime.yaml` 预览与运行日志）

## Docker 快速测试与预览（推荐，免本地环境折腾）

确保已开启 Docker Desktop 的 WSL 2 集成（或直接在 Windows 终端进入项目目录），运行：

```bash
# 1. 运行 Flutter 静态分析 + Loon 插件引擎单元测试
docker compose run --rm flutter-test

# 2. 启动浏览器可视化预览（打开 http://localhost:8080 体验 Clash Mi UI 与 Loon 插件中心）
docker compose up flutter-web

# 3. 运行 Go 内核单元测试
docker compose run --rm go-test
```

## Windows 本地快速验证

在 Windows PowerShell 中进入项目目录执行：

```powershell
# 1. 补齐 windows 与 ios 平台工程模板（不会覆盖已有 lib/ 与 test/）
flutter create --platforms=windows,ios .

# 2. 安装依赖并运行 Loon 引擎单元测试
flutter pub get
flutter test

# 3. 运行 Windows 桌面端（无需 mihomo.exe 即可体验 Mock 模式；如未装 VS C++ 可改用 -d chrome）
flutter run -d windows
```

如需在 Windows 上真实接管代理测试：下载官方 `mihomo` Windows 可执行文件重命名为 `mihomo.exe`，放到项目根目录（或在设置页指定路径），然后点击首页连接按钮即可自动切换为 **Windows Mihomo** 真实内核模式。

## iOS 占位标识

集中定义在 `ios/Config/AppIdentifiers.xcconfig` 与 `lib/core/constants.dart` 中：

- 主应用 Bundle ID：`com.lumax.app`
- PacketTunnel 扩展 ID：`com.lumax.app.PacketTunnel`
- App Group：`group.com.lumax.app`
