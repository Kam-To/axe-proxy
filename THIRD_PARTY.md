# Third-party software

The [MIT license](LICENSE) covers the axe-proxy source and its benchmark fixture. No AXe source, binary, framework or XcodeBuildMCP package is checked into this repository.

## AXe

[AXe](https://github.com/cameroncooke/AXe/tree/v2.3.0) by Cameron Cooke and contributors provides simulator automation under the [GNU General Public License v3.0 only](https://github.com/cameroncooke/AXe/blob/v2.3.0/README.md#licence) (GPL-3.0-only). The proxy launches the upstream executable and exchanges commands over its [Serve interface](https://github.com/cameroncooke/AXe/blob/v2.3.0/README.md#serve-one-process-for-many-commands).

The [installer](scripts/install.zsh) downloads the [official v2.3.0 release](https://github.com/cameroncooke/AXe/releases/tag/v2.3.0) separately.

| Item | Pinned value |
| --- | --- |
| Archive | `AXe-macOS-v2.3.0-universal.tar.gz` |
| SHA-256 | `30ce35792b98bf65374383ff68c764a55241402b4948f8bf660b156ddcb0357a` |

The unmodified archive contents go under `<prefix>/libexec/axe-proxy/`. See `AXe_AXe.bundle/Contents/Resources/licenses/axe/` there for `LICENSE` and `THIRD_PARTY_LICENSES`. Keep downloaded files out of source releases. Review the upstream terms before distributing any installed binaries.

## Optional integration

[XcodeBuildMCP](https://github.com/getsentry/XcodeBuildMCP) and the [MCP TypeScript SDK](https://github.com/modelcontextprotocol/typescript-sdk) are used by the optional [smoke test](scripts/test-mcp.mjs) from an existing local npm installation. The proxy itself has no Node dependency.
