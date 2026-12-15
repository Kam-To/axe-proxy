#!/bin/zsh
# Install locally without changing PATH or the XcodeBuildMCP bundle.
set -euo pipefail
die() { print -u2 -r -- "$*"; exit 1; }
(( $# <= 1 )) || die "Usage: scripts/install.zsh [prefix]"
root=${0:a:h:h}
prefix=${1:-$root/.local}
prefix=${prefix:a}
archive=$root/.build/AXe-v2.3.0.tar.gz
if (( ${+AXE_ARCHIVE} )); then
  [[ -f "$AXE_ARCHIVE" ]] || die "AXE_ARCHIVE is not a file: $AXE_ARCHIVE"
  archive=${AXE_ARCHIVE:a}
fi
cd "$root"

digest=30ce35792b98bf65374383ff68c764a55241402b4948f8bf660b156ddcb0357a
url=https://github.com/cameroncooke/AXe/releases/download/v2.3.0/AXe-macOS-v2.3.0-universal.tar.gz
verify() {
  [[ $(shasum -a 256 < "$1" | cut -d' ' -f1) == "$digest" ]] || die "Unexpected AXe checksum for $1"
}
download='' stage='' lock=''
cleanup() {
  if [[ -n $download ]]; then rm -f "$download"; fi
  if [[ -n $stage ]]; then rm -rf "$stage"; fi
  if [[ -n $lock ]]; then rmdir "$lock"; fi
}
trap cleanup EXIT
if [[ -f $archive ]]; then
  verify "$archive"
else
  mkdir -p .build
  download=$(mktemp "$archive.XXXXXXXX")
  curl -fsSL --proto '=https' --retry 2 "$url" -o "$download"
  verify "$download"
  mv "$download" "$archive"
  download=''
fi

swift build -c release
bin=$(swift build -c release --show-bin-path)
mkdir -p "$prefix/bin" "$prefix/libexec"
mkdir "$prefix/.axe-proxy-install.lock" || die "Could not lock $prefix for installation"
lock=$prefix/.axe-proxy-install.lock
stage=$(mktemp -d "$prefix/.axe-proxy.XXXXXXXX")
target=$prefix/libexec/axe-proxy
proxy=$prefix/bin/axe-proxy
mkdir -p "$stage/bin" "$stage/libexec/axe-proxy"
tar -xzf "$archive" -C "$stage/libexec/axe-proxy"
install -m 755 "$bin/axe-proxy" "$stage/bin/axe-proxy"
unset AXE_PROXY_AXE
[[ -x "$stage/libexec/axe-proxy/axe" ]] || die "AXe executable missing from the archive"
"$stage/bin/axe-proxy" proxy doctor >/dev/null

# Never merge a new framework tree with an existing installation.
[[ ! -L $proxy && ! -L $target ]] || die "Refusing to replace a symlink in $prefix"
if [[ -d $target ]]; then
  [[ -x "$target/axe" ]] && diff --no-dereference -qr "$stage/libexec/axe-proxy" "$target" >/dev/null ||
    die "AXe files differ in $target. Choose a fresh prefix."
  [[ ! -e $proxy || -f $proxy ]] || die "Cannot install over $proxy"
else
  [[ ! -e $target && ! -e $proxy ]] || die "Existing installation in $prefix. Choose a fresh prefix."
  mv "$stage/libexec/axe-proxy" "$target"
fi
mv -f "$stage/bin/axe-proxy" "$proxy"
"$proxy" proxy doctor
echo "XCODEBUILDMCP_AXE_PATH=$proxy"
