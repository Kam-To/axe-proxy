# FrameBench 交互基准

[English](README.md) · [返回 axe-proxy](../README.zh-CN.md)

2026-12-16，M5 Pro 48 GB，Xcode 27.2，iOS 26.5 模拟器。两台 iPhone 16 都使用 SimSlim，保留 web 和 photos。代理与直接执行均使用同一份 AXe 2.3.0，默认坐标点击，命令之间不插入固定等待。

## 单机

每种模式各三轮，每轮 12 次有效操作。轮次的执行顺序交替。每轮第 0 步用于预热，记录在 CSV 中，排除在统计之外。计时包含启动每条 CLI 命令，未计入 Codex 推理和 MCP 转发时间。

| 指标 | 直接 AXe | axe-proxy |
| --- | ---: | ---: |
| 读取 UI 中位耗时 | 106.79 ms | 31.57 ms |
| 点击命令返回中位耗时 | 66.79 ms | 50.72 ms |
| 点击开始到确认切换中位耗时 | 419.88 ms | 408.18 ms |
| 单步总耗时中位数 | 521.40 ms | 437.12 ms |
| 12 步总耗时，第 1 轮 | 6.489 s | 5.244 s |
| 第 2 轮 | 6.437 s | 5.285 s |
| 第 3 轮 | 6.332 s | 5.132 s |

[原始数据](frame.csv)显示，两种方式各验证了 36 次切换。代理的 12 步总耗时中位数减少约 18.5%。单步中每次都会读取页面，发送一次点击，然后持续查询，直到页面的 Ready 序号增加 1。confirmed_ms 已包含 tap_ms。cycle_ms 包含点击前的读取和点击后的验证，不能解读为硬件触控延迟。轮询次数的中位数从 3 次增加到 12 次。高频查询有额外开销，本轮没有测试功耗或整机 CPU。

## 两台并行

[设备 A](pair-a.csv) 和 [设备 B](pair-b.csv) 同时执行上述脚本，各跑一轮。每台先直连再走代理。两台均完成全部切换，各有独立的 Serve PID。表中记录各台自身完成 12 步的时间。

| 设备 | 直接 AXe | axe-proxy |
| --- | ---: | ---: |
| A | 6.443 s | 5.274 s |
| B | 6.395 s | 5.282 s |

## 复测

本仓库提供从原版 FrameBench 交互界面独立出来的 [SwiftUI 样例](FrameBench/FrameBench.swift)，在动画结束后更新 Ready 序号。脚本会在竖屏 393 × 852 点的专用模拟器上反复点击 **(195, 105)**。可使用 iOS 18 及以上版本的 iPhone 16，无需 SimSlim。测试期间请保持样例处于前台。

启动专用模拟器，用 `xcrun simctl list devices booted` 找到 UUID，替换占位符。在仓库根目录执行以下命令。

```zsh
scripts/install.zsh
UDID='<simulator-uuid>'
scripts/install-fixture.zsh "$UDID"
# 等待列表显示 Ready0
scripts/bench.zsh "$UDID" 3 > .build/frame.csv
scripts/summarize.zsh .build/frame.csv
```

双机复测时，分别安装样例，在两个终端内同时运行测试，使用不同的 UUID 和输出文件。只核对已有数据时，直接运行 `scripts/summarize.zsh Benchmarks/frame.csv` 即可。另可按[接入验证说明](../README.zh-CN.md#验证)运行可选的 XcodeBuildMCP 测试。

测试结束后，可在每台设备上执行清理。

```zsh
.local/bin/axe-proxy proxy stop "$UDID"
xcrun simctl uninstall "$UDID" local.axeproxy.FrameBench
```

## 独立样例复测

使用本仓库中的独立样例进行了[一轮复测](fixture.csv)，每组 12 步，直连耗时 6.327 s，代理耗时 5.170 s。这轮数据单独保存，未纳入原有三轮的统计。
