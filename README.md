# axe-proxy

让反复执行的 AXe 命令复用同一台 iOS 模拟器的 `axe serve` 会话。代理是 Swift 6 命令行程序，兼容 XcodeBuildMCP 2.7.0 的 `axePath` 配置。每个 UDID 独立处理请求，同一设备串行执行，不同设备可以并行。

在 iOS 26.5 的 FrameBench 交互测试中，代理将读取 UI 的中位耗时从 106.79 ms 降至 31.57 ms，12 次完整操作从 6.44 s 降至 5.24 s。详见[测试方法与数据](Benchmarks/README.md)。

## 本地安装

需要 macOS、Xcode 和 Swift 6。测试环境为 Apple Silicon 与 Xcode 27.2。安装脚本下载 [AXe 2.3.0](https://github.com/cameroncooke/AXe/releases/tag/v2.3.0) 官方发行包，校验固定的 SHA-256，使用 SwiftPM 构建代理。运行时无需 Homebrew、Node 或单独安装系统服务。

```zsh
cd /path/to/axe-proxy
scripts/install.zsh
pr="$PWD/.local/bin/axe-proxy"
"$pr" proxy doctor
"$pr" proxy version
"$pr" --version
```

默认安装在仓库的 `.local` 目录，AXe、配套资源和框架放在 `.local/libexec/axe-proxy`。可以向安装脚本传入专用安装前缀，也可以用 `AXE_ARCHIVE` 指向已下载的官方压缩包。更新之前先运行 `"$pr" proxy stop`。

已有 AXe 时也可执行 `swift build -c release` 并将 `AXE_PROXY_AXE` 设置为原版 AXe 可执行文件的绝对路径，直接使用 `.build/release/axe-proxy`。查找优先级依次为该变量、安装前缀下的配套 AXe、PATH 中的 axe。避免把原版 AXe 路径指回代理。

## 用法

先启动模拟器。通过 `xcrun simctl list devices booted` 找到 UUID，再替换以下示例中的占位值。首次受支持的调用会自动启动会话。

```zsh
export UDID='<simulator-uuid>'
"$pr" describe-ui --udid "$UDID"
"$pr" tap --label 'Open station' --udid "$UDID"
"$pr" describe-ui --agent --udid "$UDID"
"$pr" proxy status
"$pr" proxy stop "$UDID"
```

- `proxy status` 或 `proxy stats` 返回当前配置下的活跃设备列表，可加 UUID 限定设备。每条包含代理 PID、Serve PID、启动次数、请求数、失败数与耗时。耗时从向 Serve 提交命令开始，包含响应转换，排除 CLI 启动、排队和首次创建会话。统计保存在进程内，停止后清零。
- `proxy stop` 不带 UUID 时停止当前配置下全部代理会话。已启动的模拟器保持运行。AXe 自身管理 HID Broker 的生命周期。
- `AXE_PROXY_IDLE_SECONDS` 控制空闲回收，默认 300 秒，范围 1–86400。查询状态不会延长会话。切换 Xcode、AXe、设备集或超时配置前应先停止旧会话。应用在模拟器重启后若返回过时界面，可用 `proxy stop "$UDID"` 清除对应会话。
- `proxy doctor` 显示 AXe 路径、运行目录、空闲超时和 AXe 版本。`proxy version` 显示代理自身版本。

## 接入 XcodeBuildMCP

对启动 XcodeBuildMCP 的进程设置环境变量，值必须是代理的绝对路径。单次验证可在有 XcodeBuildMCP CLI 的终端中执行以下命令。

```zsh
XCODEBUILDMCP_AXE_PATH="$pr" xcodebuildmcp ui-automation snapshot-ui --simulator-id "$UDID"
"$pr" proxy status
```

持久启用时，在已有 Codex MCP 服务条目的 env 中合并如下设置，保留已有变量，使用实际服务名称和对应路径，然后重新启动该 MCP 服务。

```toml
[mcp_servers.xcodebuildmcp.env]
XCODEBUILDMCP_AXE_PATH = "/absolute/path/to/axe-proxy/.local/bin/axe-proxy"
```

确认调用两次 `snapshot_ui` 后同一设备的 `commands` 增长、`servePID` 不变。撤销时移除变量，重启 MCP 服务，执行 `proxy stop`。安装脚本不写入 Codex 配置，也不会替换 XcodeBuildMCP 自带的 AXe。

## 支持范围与故障处理

| 请求 | 行为 |
| --- | --- |
| describe-ui、tap、swipe、drag、draw、type、button、key、key-combo、key-sequence、gesture、touch、slider | 带有效模拟器 UUID 的常用形式走 Serve |
| 默认 describe-ui | 从 Serve 的 JSON 信封取出可访问性树，保留数据结构，空白和键顺序可变化 |
| 前置 --output json、--agent | 直接传回 JSON 行 |
| 普通输入命令 | 返回 Serve 提供的消息和成功或失败状态。各类诊断文字和错误退出码可能与 AXe 有差异 |
| batch、截图、录屏、显式设备集、文件或标准输入、多行参数、非模拟器 UUID、未知命令等 | 原始 argv 直接交给 AXe。此类命令不经代理队列，不计入统计 |

每台设备启动一个按需工作进程，持有一个 Serve 子进程。只用本机 Unix 域套接字，运行目录权限 0700，双向校验用户身份。工作进程按设备加锁，同一设备每次只允许一条在途命令。命令文本通过标准输入按行发送，不经过 shell。Serve 通过 AXe 官方接口自行管理 HID 连接。

若 Serve 启动时未就绪，命令尚未提交，代理可直接交给普通 AXe。若在输入提交后丢失响应，代理报告结果未知，**不会重放点击**。先检查页面，下一次请求按需重建会话。工作进程等待 Serve 回复的上限为 120 秒，客户端等待代理上限为 150 秒，请求上限 1 MiB，Serve 单行回复上限 16 MiB。需要更长时间或特殊输出形式时直接使用原版 AXe。

## 验证

```zsh
swift test
swift build -c release
scripts/test-integration.zsh
```

集成测试使用独立的模拟 AXe，覆盖并发冷启动、设备隔离、进程异常退出、避免重放、回退、停止和空闲回收，无需启动模拟器。

在专用 FrameBench 交互测试机上，以下可选测试使用已有 XcodeBuildMCP npm 安装中的 MCP SDK，通过独立的 stdio 服务验证一次读取、按引用点击和再次读取。需要 Node，仅用于此测试。

```zsh
node scripts/test-mcp.mjs /path/to/node_modules/xcodebuildmcp "$UDID"
```
