# Changelog

## 0.2.0 (2026-12-18)

- Reuse the simulator's existing AXe Serve session for `screenshot`, including captures with `--screen-id` and `--screen-uuid`.
- Resolve relative paths and default screenshot filenames in the caller's working directory. Preserve the saved path on stdout, the normal save message on stderr and the full JSON result with leading `--output json`.
- Keep `record-video` running directly through AXe so recording can continue while the session handles screenshots and UI commands.

## 0.1.0 (2026-12-16)

- Reuse an AXe Serve session for each simulator UUID. Serialize requests per device and run different devices in parallel.
- Return accessibility trees and input responses to CLI callers and XcodeBuildMCP. Forward unsupported invocations directly to AXe.
- Inspect and stop sessions with `proxy doctor`, `proxy status` and `proxy stop`. Reclaim idle workers after a configurable timeout.
- Guard against recursive forwarding and report uncertain input outcomes without replaying them.
- Include a checksum-verified local installer, an isolated mock test suite and a standalone FrameBench simulator app with recorded timings.
