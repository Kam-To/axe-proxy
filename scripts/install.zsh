#!/bin/zsh
# Install locally, without changing PATH or the XcodeBuildMCP bundle.
set -euo pipefail
cd ${0:a:h:h}
prefix=${1:-$PWD/.local}
prefix=${prefix:a}
digest=30ce35792b98bf65374383ff68c764a55241402b4948f8bf660b156ddcb0357a
url=https://github.com/cameroncooke/AXe/releases/download/v2.3.0/AXe-macOS-v2.3.0-universal.tar.gz
mkdir -p "$prefix/bin" "$prefix/libexec/axe-proxy" .build
archive=${AXE_ARCHIVE:-$PWD/.build/AXe-v2.3.0.tar.gz}
if [[ ! -f "$archive" ]]; then
  curl -fLSs --retry 2 "$url" -o "$archive.part"
  mv "$archive.part" "$archive"
fi
[[ $(shasum -a 256 "$archive" | cut -d' ' -f1) == "$digest" ]] || { echo "Unexpected AXe checksum" >&2; exit 1; }
swift build -c release
bin=$(swift build -c release --show-bin-path)
tar -xzf "$archive" -C "$prefix/libexec/axe-proxy"
install -m 755 "$bin/axe-proxy" "$prefix/bin/axe-proxy"
"$prefix/bin/axe-proxy" proxy doctor
echo "XCODEBUILDMCP_AXE_PATH=$prefix/bin/axe-proxy"
