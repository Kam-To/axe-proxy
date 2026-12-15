# FrameBench

[简体中文](README.zh-CN.md) · [Back to axe-proxy](../README.md)

FrameBench measures the time it takes to read a simulator's UI, send a tap and **verify the resulting screen**. It uses the same AXe binary for direct and proxied commands.

## Reproduce the test

Use a dedicated, booted iPhone simulator with iOS 18+ and a 393 × 852 point screen in portrait, such as an iPhone 16. The script taps **(195, 105)** repeatedly. Keep FrameBench in the foreground and avoid interacting with that simulator until the test finishes. SimSlim is optional.

Run from the repository root. Replace the UUID below with the one shown by `xcrun simctl list devices booted`.

```zsh
scripts/install.zsh
UDID='<simulator-uuid>'
scripts/install-fixture.zsh "$UDID"
```

Once the list shows `Ready0`, collect three rounds. The [SwiftUI fixture](FrameBench/FrameBench.swift) is built with the simulator SDK and installed as `local.axeproxy.FrameBench`.

```zsh
scripts/bench.zsh "$UDID" 3 > .build/frame.csv
scripts/summarize.zsh .build/frame.csv
```

For a pair, install the fixture on both simulators, then run the benchmark in two terminals with distinct UUIDs and output files. For a quick check of the committed data without launching a simulator, run `scripts/summarize.zsh Benchmarks/frame.csv`.

### Optional XcodeBuildMCP check

With the fixture still open, use Node and an existing npm installation of XcodeBuildMCP 2.7.0 with its MCP SDK in the same `node_modules` folder. The test starts a stdio server, reads the UI, taps a button by element reference and checks for the opposite button.

```zsh
node scripts/test-mcp.mjs /path/to/node_modules/xcodebuildmcp "$UDID"
```

When done, clean up each device.

```zsh
.local/bin/axe-proxy proxy stop "$UDID"
xcrun simctl uninstall "$UDID" local.axeproxy.FrameBench
```

## Recorded results

December 16, 2026 · M5 Pro with 48 GB RAM · Xcode 27.2 · iOS 26.5 · iPhone 16 · SimSlim with Web and Photos enabled · AXe 2.3.0.

The [original run](frame.csv) used FrameBench's interaction view. Each mode completed 36 measured transitions over three rounds. The script alternates which mode runs first. Step 0 warms up each mode each round and is recorded but excluded from the results. Timing includes CLI launch overhead. MCP calls and model inference are outside the timed loop.

| Metric | Direct | Proxy |
| --- | ---: | ---: |
| Median read | 106.79 ms | 31.57 ms |
| Median tap command | 66.79 ms | 50.72 ms |
| Median tap to confirmation | 419.88 ms | 408.18 ms |
| Median complete step | 521.40 ms | 437.12 ms |
| 12 steps, round 1 | 6.489 s | 5.244 s |
| 12 steps, round 2 | 6.437 s | 5.285 s |
| 12 steps, round 3 | 6.332 s | 5.132 s |
| **Median 12-step total** | **6.437 s** | **5.244 s** |

Each step starts with a UI read (`read_ms`). After the tap, the script polls without an added delay until the app increments its `Ready` counter at animation completion. `confirmed_ms` already includes `tap_ms`. `cycle_ms` covers the whole step. The median number of verification reads rose from 3 to 12. Polling has a cost, and this test cannot establish CPU, memory or energy savings.

### Two simultaneous simulators

Both devices ran one direct round followed by one proxy round, each using a separate Serve session. These are elapsed times per device.

| Recording | Direct | Proxy |
| --- | ---: | ---: |
| [Device A](pair-a.csv) | 6.443 s | 5.274 s |
| [Device B](pair-b.csv) | 6.395 s | 5.282 s |

### Standalone fixture check

The bundled app extracts the original interaction view into a standalone target. A [separate verification run](fixture.csv) completed 12 steps per mode in 6.327 s direct and 5.170 s through the proxy. This one-round check is excluded from the three-round medians above.
