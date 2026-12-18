# axe-proxy

[简体中文](README.zh-CN.md) · [Benchmarks](Benchmarks/README.md) · [Contributing](CONTRIBUTING.md)

Run repeated iOS Simulator UI commands through a persistent [AXe](https://github.com/cameroncooke/AXe) session. Point XcodeBuildMCP at one executable or call it from a script. Each simulator gets its own `axe serve` process on demand. Requests for the same device run in order, and separate devices can run in parallel.

## Install with an AI agent

Copy this prompt into Codex, Claude Code or another coding agent on your Mac. The agent configures your existing XcodeBuildMCP or MobileBuildMCP server once for all projects in that client.

```text
Install, configure and verify axe-proxy using https://raw.githubusercontent.com/Kam-To/axe-proxy/main/INSTALL.md
```

The [installation guide](INSTALL.md) covers setup, verification and rollback. For manual setup, [follow these steps](#try-it).

## Performance

On one iPhone 16 simulator running iOS 26.5, reusing the session cut median UI read time by **70%**. A full sequence of 12 verified page changes took **18.5%** less time.

| Median | AXe 2.3.0 | Via axe-proxy |
| --- | ---: | ---: |
| Read UI | 106.79 ms | 31.57 ms |
| Tap to verified page change | 419.88 ms | 408.18 ms |
| 12 read → tap → verify steps | 6.437 s | 5.244 s |

Most of the gain came from faster reads. The app still had to finish each transition. [Reproduce the benchmark](Benchmarks/README.md) or [inspect the raw timings](Benchmarks/frame.csv). These are warm CLI timings on one Mac. The test did not measure CPU or memory savings.

## Try it

Use a Mac with full Xcode, Swift 6 and an installed iOS Simulator runtime. The proxy targets macOS 14+. Check [AXe's Xcode compatibility](https://github.com/cameroncooke/AXe/blob/v2.3.0/README.md#xcode-compatibility) for the simulator tools. Tested on Apple silicon with Xcode 27.2.

From the repository root, run the installer and find a **booted** simulator.

```zsh
scripts/install.zsh
pr="$PWD/.local/bin/axe-proxy"
"$pr" proxy doctor
xcrun simctl list devices booted
```

Replace the placeholder with the simulator UUID. These commands only read the UI.

```zsh
UDID='<simulator-uuid>'
for i in 1 2; do
  "$pr" describe-ui --udid "$UDID" > /dev/null
  "$pr" proxy status "$UDID"
done
```

Look for the same `servePID` and a higher `commands` count on the second call. Omit `> /dev/null` to see the accessibility tree. No background service setup or PATH changes are needed.

## Connect XcodeBuildMCP

Tested with [XcodeBuildMCP](https://github.com/getsentry/XcodeBuildMCP) 2.7.0. Set `XCODEBUILDMCP_AXE_PATH` to the **absolute path of the proxy** in the environment of the MCP server. The installer prints this path. For [MobileBuildMCP](https://www.mobilebuildmcp.com/docs/env-vars), use `MOBILEBUILDMCP_AXE_PATH` instead. See [server configuration](INSTALL.md#3-connect-an-existing-mcp-server).

Configure the server once per user. If Codex gets XcodeBuildMCP from a plugin, follow the [complete user-level example](INSTALL.md#codex). If `~/.codex/config.toml` already defines the server, merge only the variable into its environment. Use the actual server name and replace the example path.

```toml
[mcp_servers.xcodebuildmcp.env]
XCODEBUILDMCP_AXE_PATH = "/Users/example/.local/share/axe-proxy/bin/axe-proxy"
```

Verify in a fresh client session in an empty directory. Call `snapshot_ui` twice on the same simulator and check that `"$pr" proxy status "$UDID"` shows the same `servePID` and increasing `commands`. A project’s `axePath` can override the default. The install script alone leaves MCP settings and bundled AXe untouched. See [rollback instructions](INSTALL.md#undo-or-update).

## What runs through the session?

| Invocation | Behavior |
| --- | --- |
| `describe-ui --udid UUID` | Returns the accessibility tree. JSON whitespace and key order can change. |
| `screenshot --udid UUID [--output PATH]` | Reuses Serve and prints the saved PNG path. Relative paths and the default filename use the caller's working directory. |
| `tap`, `swipe`, `drag`, `draw`, `type`, `button`, `key`, `key-combo`, `key-sequence`, `gesture`, `touch`, `slider` with a simulator UUID | Runs common forms through Serve. Diagnostic text and error exit codes can differ from AXe. |
| Supported commands with leading `--output json` or command flag `--agent` | Returns the JSON line from Serve. |
| `record-video`, `batch` and other unsupported commands | Executes AXe directly with the original arguments. |

Use `"$pr" screenshot --udid "$UDID" --output screen.png` to save a file, or pass an existing directory for a timestamped name. Add `--output json` before `screenshot` to get the full JSON result. Screenshots can select a display with both `--screen-id` and `--screen-uuid`. Options such as `--verbose` go directly to AXe.

A missing or ambiguous UUID, `--device-set`, `--file`, `--stdin`, multiline arguments and help options also select direct execution. Direct calls bypass the per-device queue and statistics. Avoid mixing direct and queued gestures on one device when order matters.

## Manage sessions

```zsh
"$pr" proxy version          # proxy version
"$pr" --version              # upstream AXe version
"$pr" proxy status           # JSON, also available as proxy stats
"$pr" proxy stop "$UDID"     # stop one worker, leave the simulator running
"$pr" proxy stop             # stop all workers for this configuration
```

A worker's counters reset on exit. `lastMS` and `totalMS` cover the Serve request and response conversion. They exclude CLI startup, queue time and session creation. Status checks do not extend the idle timeout.

- **Idle timeout.** `AXE_PROXY_IDLE_SECONDS` defaults to 300 seconds and is clamped to 1–86400. Stop old workers before changing the timeout, AXe binary, Xcode or device set.
- **Stale UI.** After rebooting a simulator, use `proxy stop` with its UUID to force a new session.
- **Lost response.** If Serve cannot start, the proxy can fall back to AXe before sending the command. If a response is lost after dispatch, the proxy reports an unknown outcome. **Check the UI before retrying.** The proxy never replays that action automatically.
- **Limits.** The worker waits up to 120 seconds for Serve. The client waits up to 150 seconds for the worker. Requests are limited to 1 MiB and Serve replies to 16 MiB per line. Use AXe directly for larger jobs.

Workers use same-user Unix sockets. Read the [security notes](SECURITY.md) before running on a shared Mac.

## Installation options

`scripts/install.zsh [prefix]` builds with SwiftPM, checks the pinned SHA-256 of the [AXe 2.3.0 release](https://github.com/cameroncooke/AXe/releases/tag/v2.3.0) and verifies the staged install. The default prefix is `.local`. Use a dedicated prefix. If the existing AXe payload differs, choose a fresh one. Stop workers before upgrading.

```zsh
# Use an already downloaded upstream archive
AXE_ARCHIVE=/path/to/AXe-macOS-v2.3.0-universal.tar.gz scripts/install.zsh

# Or use an existing AXe installation
swift build -c release
export AXE_PROXY_AXE=/absolute/path/to/axe
.build/release/axe-proxy proxy doctor
```

Resolution order is `AXE_PROXY_AXE`, then `<prefix>/libexec/axe-proxy/axe`, then `axe` on PATH. Point `AXE_PROXY_AXE` at the original AXe binary. To uninstall, disconnect the MCP override, stop workers and remove `bin/axe-proxy` and `libexec/axe-proxy` under your chosen prefix.

## License

[MIT](LICENSE) for axe-proxy and its benchmark fixture. [AXe](https://github.com/cameroncooke/AXe/blob/v2.3.0/README.md#licence) is a separate GPL-3.0 executable. The installer downloads it from upstream and preserves its license files. This repository contains no AXe binaries. See [third-party notices](THIRD_PARTY.md).
