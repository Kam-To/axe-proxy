# Contributing to axe-proxy

Use macOS with a Swift 6 toolchain. No AXe installation, network download or booted simulator is required for the default tests.

```zsh
swift test
swift build -c release
scripts/test-integration.zsh
scripts/test-install.zsh
for file in Benchmarks/*.csv; do scripts/summarize.zsh "$file"; done
```

## What to test

- **Routing.** Keep command selection conservative in [Routing.swift](Sources/AxeProxy/Routing.swift). Include tests for token quoting, passthrough and the reply shape XcodeBuildMCP receives.
- **Session lifecycle.** [The integration script](scripts/test-integration.zsh) runs a mock AXe with isolated temporary paths. Cover concurrent startup, independent devices, worker failure and cleanup. Never replay an input after dispatch.
- **Installer.** Check both a fresh prefix and a reinstall. Keep network downloads pinned to an official archive and verify its checksum before extraction. Keep downloaded frameworks out of Git.
- **Performance.** Use the [FrameBench instructions](Benchmarks/README.md) with the same AXe executable for both modes. Report the environment, warmups, polling behavior and raw samples. Explain how the app confirmed each change.

For a bug report, share a minimal redacted command, version numbers and whether the original AXe command behaves differently. Follow [SECURITY.md](SECURITY.md) for sensitive reports.

Keep English and Chinese usage examples in sync when changing the CLI. Include the tests you ran in your pull request.
