# Changelog

## 0.1.0 (unreleased)

- Reuse an AXe Serve session for each simulator UUID. Serialize requests per device and run different devices in parallel.
- Return accessibility trees and input responses to CLI callers and XcodeBuildMCP. Forward unsupported invocations directly to AXe.
- Inspect and stop sessions with `proxy doctor`, `proxy status` and `proxy stop`. Reclaim idle workers after a configurable timeout.
- Guard against recursive forwarding and report uncertain input outcomes without replaying them.
- Include a checksum-verified local installer, an isolated mock test suite and a standalone FrameBench simulator app with recorded timings.
