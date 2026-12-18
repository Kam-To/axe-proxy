# axe-proxy

[English](README.md) · [基准测试](Benchmarks/README.zh-CN.md) · [贡献指南](CONTRIBUTING.md)

让反复执行的 AXe 命令复用同一台 iOS 模拟器的 `axe serve` 会话。代理是 Swift 6 命令行程序，兼容 XcodeBuildMCP 2.7.0 的 `axePath` 配置。每个 UDID 独立处理请求，同一设备串行执行，不同设备可以并行。

## 让 AI Agent 安装

把下面这句话复制给 Mac 上的 Codex、Claude Code 或其他编程 Agent。如果已配置 XcodeBuildMCP 或 MobileBuildMCP，Agent 会为当前客户端设置用户级默认值，所有项目共用，无需逐个配置。

```text
请按照 https://raw.githubusercontent.com/Kam-To/axe-proxy/main/INSTALL.md 安装、配置并验证 axe-proxy。
```

[安装指南](INSTALL.md)包含配置、验证和撤销步骤。也可以[手动安装](#本地安装)。

## 性能

在一台 iOS 26.5 的 iPhone 16 模拟器上，读取 UI 的中位耗时降低约 **70%**，完成 12 次已验证的页面切换节省约 **18.5%** 的时间。

| 中位耗时 | 直连 AXe 2.3.0 | axe-proxy |
| --- | ---: | ---: |
| 读取 UI | 106.79 ms | 31.57 ms |
| 点击到确认页面切换 | 419.88 ms | 408.18 ms |
| 12 次读取、点击、验证 | 6.437 s | 5.244 s |

提速主要来自读取 UI，页面动画仍需要时间。数据来自同一台 Mac 上的预热测试，未测量 CPU 和内存节省量。详见[测试方法与原始数据](Benchmarks/README.zh-CN.md)。

## 本地安装

需要完整的 Xcode、Swift 6 和 iOS 模拟器运行时。代理的最低部署目标为 macOS 14，使用模拟器还需要满足 [AXe 对 Xcode 的要求](https://github.com/cameroncooke/AXe/blob/v2.3.0/README.md#xcode-compatibility)。测试环境为 Apple Silicon 与 Xcode 27.2。安装脚本下载 [AXe 2.3.0](https://github.com/cameroncooke/AXe/releases/tag/v2.3.0) 官方发行包，校验固定的 SHA-256，使用 SwiftPM 构建代理。运行时无需 Homebrew、Node 或单独安装系统服务。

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

先启动模拟器。通过 `xcrun simctl list devices booted` 找到 UUID，再替换以下示例中的占位值。首次调用会自动启动会话。以下命令只读取界面，第二次输出的 `servePID` 应保持不变，`commands` 应增加。去掉重定向即可查看 UI 树。

```zsh
UDID='<simulator-uuid>'
for i in 1 2; do
  "$pr" describe-ui --udid "$UDID" > /dev/null
  "$pr" proxy status "$UDID"
done
```

- `proxy status` 或 `proxy stats` 返回当前配置下的活跃设备列表，可加 UUID 限定设备。每条包含代理 PID、Serve PID、启动次数、请求数、失败数与耗时。耗时从向 Serve 提交命令开始，包含响应转换，排除 CLI 启动、排队和首次创建会话。统计保存在进程内，停止后清零。
- `proxy stop` 不带 UUID 时停止当前配置下全部代理会话。已启动的模拟器保持运行。AXe 自身管理 HID Broker 的生命周期。
- `AXE_PROXY_IDLE_SECONDS` 控制空闲回收，默认 300 秒，范围 1–86400。查询状态不会延长会话。切换 Xcode、AXe、设备集或超时配置前应先停止旧会话。应用在模拟器重启后若返回过时界面，可用 `proxy stop "$UDID"` 清除对应会话。
- `proxy doctor` 显示 AXe 路径、运行目录、空闲超时和 AXe 版本。`proxy version` 显示代理自身版本。

## 接入 XcodeBuildMCP

对启动 XcodeBuildMCP 的进程设置环境变量，值必须是代理的绝对路径。如果使用 [MobileBuildMCP](https://www.mobilebuildmcp.com/docs/env-vars)，变量名改为 `MOBILEBUILDMCP_AXE_PATH`，详见[接入说明](INSTALL.md#3-connect-an-existing-mcp-server)。单次验证可在有 XcodeBuildMCP CLI 的终端中执行以下命令。

```zsh
XCODEBUILDMCP_AXE_PATH="$pr" xcodebuildmcp ui-automation snapshot-ui --simulator-id "$UDID"
"$pr" proxy status
```

在 Codex 中只需为当前用户配置一次。如果 XcodeBuildMCP 由插件提供，请参照[完整的用户级配置示例](INSTALL.md#codex)。如果 `~/.codex/config.toml` 已定义该服务，只需在已有的 `env` 中加入下面的变量，保留其他设置，并替换为实际服务名和路径。

```toml
[mcp_servers.xcodebuildmcp.env]
XCODEBUILDMCP_AXE_PATH = "/Users/example/.local/share/axe-proxy/bin/axe-proxy"
```

在空目录中新开客户端会话，对同一模拟器调用两次 `snapshot_ui`。每次用 `"$pr" proxy status "$UDID"` 检查 `commands` 是否增长、`servePID` 是否保持不变。项目已有的 `axePath` 可以覆盖用户级默认值。单独运行安装脚本不会写入 MCP 配置，也不会替换内置 AXe。详见[撤销步骤](INSTALL.md#undo-or-update)。

## 支持范围与故障处理

| 请求 | 行为 |
| --- | --- |
| describe-ui、tap、swipe、drag、draw、type、button、key、key-combo、key-sequence、gesture、touch、slider | 带有效模拟器 UUID 的常用形式走 Serve |
| 默认 describe-ui | 从 Serve 的 JSON 信封取出可访问性树，保留数据结构，空白和键顺序可变化 |
| `screenshot --udid UUID [--output PATH]` | 复用 Serve 并输出 PNG 保存路径。相对路径和默认文件名均以调用方的工作目录为准 |
| 前置 --output json、--agent | 直接传回 JSON 行 |
| 普通输入命令 | 返回 Serve 提供的消息和成功或失败状态。各类诊断文字和错误退出码可能与 AXe 有差异 |
| batch、record-video（录屏）、显式设备集、文件输入或标准输入、多行参数、非模拟器 UUID、未知命令等 | 原始 argv 直接交给 AXe。此类命令不经代理队列，不计入统计 |

用 `"$pr" screenshot --udid "$UDID" --output screen.png` 指定文件，也可传入已有目录，由 AXe 按时间戳命名。在 `screenshot` 前加 `--output json` 可获取完整 JSON 结果。指定屏幕时同时传入 `--screen-id` 和 `--screen-uuid`。带 `--verbose` 等特殊选项的截图直接交给 AXe。

每台设备启动一个按需工作进程，持有一个 Serve 子进程。只用本机 Unix 域套接字，运行目录权限 0700，双向校验用户身份。工作进程按设备加锁，同一设备每次只允许一条在途命令。命令文本通过标准输入按行发送，不经过 shell。Serve 通过 AXe 官方接口自行管理 HID 连接。

若 Serve 启动时未就绪，命令尚未提交，代理可直接交给普通 AXe。若在输入提交后丢失响应，代理报告结果未知，**不会重放点击**。先检查页面，下一次请求按需重建会话。工作进程等待 Serve 回复的上限为 120 秒，客户端等待代理上限为 150 秒，请求上限 1 MiB，Serve 单行回复上限 16 MiB。需要更长时间或特殊输出形式时直接使用原版 AXe。

## 验证

```zsh
swift test
swift build -c release
scripts/test-integration.zsh
scripts/test-install.zsh
```

集成测试使用独立的模拟 AXe，覆盖并发冷启动、设备隔离、进程异常退出、避免重放、回退、停止和空闲回收，无需启动模拟器。

在专用模拟器上执行以下可选测试。它会安装本仓库的 [FrameBench 样例](Benchmarks/README.zh-CN.md)，使用已有 XcodeBuildMCP npm 安装中的 MCP SDK，通过独立的 stdio 服务验证一次读取、按引用点击和再次读取。需要 Node，仅用于此测试。

```zsh
scripts/install-fixture.zsh "$UDID"
node scripts/test-mcp.mjs /path/to/node_modules/xcodebuildmcp "$UDID"
```

## 卸载与许可

移除 MCP 覆盖变量并重启相关服务，运行 `"$pr" proxy stop`，然后移除安装前缀下的 `bin/axe-proxy` 和 `libexec/axe-proxy`。共享 Mac 上的使用注意事项见[安全说明](SECURITY.md)。

本项目和 FrameBench 样例采用 [MIT 许可](LICENSE)。[AXe](https://github.com/cameroncooke/AXe/blob/v2.3.0/README.md#licence) 作为独立程序采用 GPL-3.0 许可，安装时从上游下载并保留其许可证。仓库不包含 AXe 二进制文件。详见[第三方说明](THIRD_PARTY.md)。
