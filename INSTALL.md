# Install axe-proxy with a coding agent

Use this guide on the Mac that runs the simulator tools. Install the CLI for the current user, connect an existing local MCP server if present, and report what you verified. Reply in the user's language. Keep the original AXe executable and unrelated settings intact.

## 1. Check the Mac

Run the following commands in zsh. Use the same shell for the examples below.

```zsh
sw_vers -productVersion
git --version
xcodebuild -version
swift --version
xcrun simctl list devices booted
```

The proxy targets macOS 14+ and needs Swift 6 to build. Use full Xcode compatible with [AXe 2.3.0](https://github.com/cameroncooke/AXe/blob/v2.3.0/README.md#xcode-compatibility). If the toolchain is missing, report the missing prerequisite. An idle or missing simulator can wait until verification. Leave the system Xcode selection unchanged.

## 2. Install for this user

Use a persistent location outside the user's project. For a fresh install, run each block in order and stop on failure. No `sudo`, Homebrew, Node, shell profile edits or global symlinks are needed.

```zsh
prefix="$HOME/.local/share/axe-proxy"
src="$prefix/src"
pr="$prefix/bin/axe-proxy"
```

If a working proxy is already configured, set `pr` to its absolute path, skip cloning and installation, and run the CLI checks below. If the prefix exists, check ownership and contents first. Reuse a verified installation or clean checkout. Leave unrelated files, local edits and untrusted checkouts untouched. Use a different dedicated prefix if needed and update all three variables.

For a new checkout only, run the following command.

```zsh
git clone --depth 1 --branch main https://github.com/Kam-To/axe-proxy.git "$src"
```

Check the origin and review [the installer](scripts/install.zsh) before running it. The script builds the Swift executable, verifies the upstream AXe archive against a pinned SHA-256 and installs AXe with its frameworks under `$prefix/libexec/axe-proxy`. For offline use with an existing checkout, set `AXE_ARCHIVE` to the official 2.3.0 archive. A checksum mismatch must stop the install.

```zsh
git -C "$src" remote get-url origin
git -C "$src" rev-parse HEAD
"$src/scripts/install.zsh" "$prefix"
```

Verify the CLI before changing any client settings.

```zsh
"$pr" proxy version
"$pr" --version
"$pr" proxy doctor
```

Expect the proxy version, the upstream AXe version and the resolved AXe path. The standard installer supplies AXe 2.3.0. `AXE_PROXY_AXE` overrides that binary. If set, check that it points to a real AXe with `serve` support. Never point it back to the proxy.

## 3. Connect an existing MCP server

Find the active local stdio server in the requesting client's MCP configuration. Identify it by its launch command, arguments and installed package, since the entry may have a custom name. If no matching server exists, leave the client configuration alone and finish the CLI checks. For multiple ambiguous matches, ask which entry to use. A remote server needs installation on its own host.

Merge **one** variable into that server's existing `env`. Use the literal absolute path printed by `print -r -- "$pr"`. The installer prints the legacy variable name even on a Mac using MobileBuildMCP.

| Server | Environment variable |
| --- | --- |
| XcodeBuildMCP 2.7.0 | `XCODEBUILDMCP_AXE_PATH` |
| [MobileBuildMCP](https://www.mobilebuildmcp.com/docs/env-vars) | `MOBILEBUILDMCP_AXE_PATH` |

- [Codex](https://developers.openai.com/codex/mcp/) uses `mcp_servers.<name>.env` in its active `config.toml`, usually `~/.codex/config.toml` or a trusted project's `.codex/config.toml`. Merge into the existing table or inline object. Avoid duplicate TOML tables.
- For [Claude Code](https://code.claude.com/docs/en/mcp) or another JSON client, use the existing server's `env` object in its current scope. For example, a project configuration may use `mcpServers.<name>.env` in `.mcp.json`.
- Preserve commands, arguments, credentials, comments and other environment entries. Record the previous value or absence of this key locally for rollback. If it already matches, skip the edit. Avoid printing secrets or committing machine-specific paths. If the only configuration is shared or managed, provide the exact override for the user to apply privately.
- Check for a project `axePath` in `.xcodebuildmcp/config.yaml` or `.mobilebuildmcp/config.yaml`. This can take precedence over the environment. Report a conflicting override instead of silently editing shared settings.

Validate the edited configuration and restart only the affected server if the client supports it. Otherwise tell the user which client or session needs a restart. The CLI works independently of MCP.

## 4. Verify session reuse

Use an already booted iOS simulator. Pick the user's selected device or the sole booted iOS simulator. If there is no clear target, skip the UI check and say why. Use the same environment as the server, including any `DEVELOPER_DIR`, `AXE_DEVICE_SET_PATH`, `AXE_PROXY_AXE` and `AXE_PROXY_IDLE_SECONDS` settings.

Replace the placeholder with the simulator UUID from step 1. These checks only read the UI. Keep the tree out of logs and the final reply.

```zsh
UDID='<booted-simulator-uuid>'
for i in 1 2; do
  "$pr" describe-ui --udid "$UDID" > /dev/null
  "$pr" proxy status "$UDID"
done
```

Both calls should succeed with the same nonempty `servePID`, increasing `commands` and unchanged `failures`. An empty list or direct CLI fallback does not verify reuse.

If the configured MCP server is available, call `snapshot_ui` twice on that simulator. Inspect `"$pr" proxy status "$UDID"` after each call. Check that the counter increases again on the same Serve process without new failures. Only mark MCP integration verified if the MCP calls reach the proxy.

Report the installed path and versions, the server entry and key changed, CLI and MCP results separately, and any pending restart or skipped check. If integration breaks, restore the prior setting.

## Undo or update

To disconnect, restore the previous server variable or remove just the key you added, then restart that server. Run `"$pr" proxy stop` to end sessions for this configuration. This leaves the simulators running.

For uninstall, remove only the proxy, its `libexec/axe-proxy` directory and any dedicated source checkout created by this installation after checking for user changes. For an update, stop sessions, verify the checkout is clean and tracks the official `main` branch, run `git -C "$src" pull --ff-only` and repeat the install and verification. If the installer reports conflicting AXe files, choose a fresh prefix.
