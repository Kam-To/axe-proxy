# Install axe-proxy with a coding agent

Use this guide on the Mac that runs the simulator tools. Install the CLI for the current user, make it the user-wide default for an existing local XcodeBuildMCP or MobileBuildMCP server across projects, and report what you verified. Reply in the user's language. Keep the original AXe executable and unrelated settings intact.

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

Configure the **user-level server** in the client that launches it. The default should work in a new project with no local configuration. The installer only prints a path. It does not edit MCP settings. A shell export alone can miss GUI clients.

Identify the local stdio server by its command, arguments and package, including servers supplied by plugins. Keep its actual name. If no matching server exists, finish the CLI checks and report that MCP was skipped. A remote server needs setup on its own host.

Set the variable for the installed package to the literal absolute path printed by `print -r -- "$pr"`.

| Server | Environment variable |
| --- | --- |
| XcodeBuildMCP 2.7.0 | `XCODEBUILDMCP_AXE_PATH` |
| [MobileBuildMCP](https://www.mobilebuildmcp.com/docs/env-vars) | `MOBILEBUILDMCP_AXE_PATH` |

### Codex

Use the active [user configuration](https://developers.openai.com/codex/mcp/), normally `~/.codex/config.toml` or `$CODEX_HOME/config.toml`.

- **Existing user entry** — Merge the variable into `mcp_servers.<name>.env`. Preserve any inline table, command, arguments, working directory, other variables and tool restrictions. Skip the edit if it already matches.
- **Plugin only** — Inspect the installed plugin's MCP definition. For a standalone command such as the Build iOS Apps plugin's `npx` launch below, add one complete **same-name** user entry with the original command, arguments and workflows plus the proxy variable. An `env` table alone lacks the required launch command. Leave the managed plugin cache untouched. Check for plugin updates that change the launch settings when upgrading.
- **Other clients** — For example, with [Claude Code](https://code.claude.com/docs/en/mcp), merge the variable into the server's user-scope environment. Keep per-project files out of the setup.

Example for a plugin-only Codex installation. Match the installed definition and replace the example path. Never append a duplicate TOML table or register an alias for the same server.

```toml
[mcp_servers.xcodebuildmcp]
command = "npx"
args = ["-y", "xcodebuildmcp@latest", "mcp"]

[mcp_servers.xcodebuildmcp.env]
XCODEBUILDMCP_ENABLED_WORKFLOWS = "simulator,ui-automation,debugging,logging"
XCODEBUILDMCP_AXE_PATH = "/Users/example/.local/share/axe-proxy/bin/axe-proxy"
```

Record the prior key or the newly created entry privately for rollback. Preserve comments and unrelated settings. Keep credentials out of logs. If a managed server depends on plugin-only resources, has restrictions you cannot preserve or the client disallows a user override, report the limitation. Leave plugin files and policy settings intact.

Validate the configuration. In Codex, run `codex mcp get xcodebuildmcp` with the actual name. Restart the affected server or open a fresh client session. Confirm there is exactly one effective server with the expected tools. If the client starts duplicates or ignores the override, roll back the added entry and report the conflict.

Existing project settings such as `.xcodebuildmcp/config.yaml` or `.mobilebuildmcp/config.yaml` can override the default via `axePath`. Report conflicts and leave existing overrides alone. Do not create project files to enable the proxy.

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

### Verify the user-wide default

1. Open a fresh session in an empty directory outside any project. Check that it has no project MCP or AXe settings. For a user-level MCP entry, unset inherited `XCODEBUILDMCP_AXE_PATH`, `MOBILEBUILDMCP_AXE_PATH` and `AXE_PATH` in the test launcher. Let the client supply the configured server environment.
2. Select the same booted simulator for this session only. Record `"$pr" proxy status "$UDID"`, call the client's `snapshot_ui` twice and check status after **each** call. Keep other requests to that simulator idle. Both calls must succeed with increasing `commands`, the same `servePID` and no new failures. XcodeBuildMCP 2.7.0 uses `simctl` for its own screenshot tool, so that tool cannot verify AXe routing.
3. Report the installed path, versions, client, server name, configuration scope and verification results. Distinguish CLI success from MCP success. Identify any pending restart or skipped check. A successful test in a project that already sets `axePath` does not establish the user-wide default.

## Undo or update

For an existing user entry, restore the previous variable or remove only the key you added. For a new entry copied from a plugin, remove that entry including its environment after checking for later edits. Restart the client and check that the original server is available. Run `"$pr" proxy stop` to end proxy sessions. Simulators remain running.

For uninstall, remove only the proxy, its `libexec/axe-proxy` directory and any dedicated source checkout created by this installation after checking for user changes. For an update, stop sessions, verify the checkout is clean and tracks the official `main` branch, run `git -C "$src" pull --ff-only` and repeat the install and verification. If the installer reports conflicting AXe files, choose a fresh prefix.
