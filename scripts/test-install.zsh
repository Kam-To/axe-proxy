#!/bin/zsh
# Verify rejection paths without Xcode or network access.
set -euo pipefail
installer=${0:a:h}/install.zsh
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
cd "$sandbox"
mkdir -p tools 'old prefix/bin' 'old prefix/libexec/axe-proxy'
echo original > 'old prefix/bin/axe-proxy'
echo original > 'old prefix/libexec/axe-proxy/axe'
cp -R 'old prefix' expected
for name in swift curl; do
  printf '#!/bin/zsh\ntouch "${0:a:h}/unexpected"\nexit 1\n' > "tools/$name"
  chmod +x "tools/$name"
done
export PATH="$sandbox/tools:$PATH"
reject() {
  if AXE_ARCHIVE="$1" "$installer" 'old prefix' > log 2>&1; then
    echo "Installer accepted $1" >&2
    exit 1
  fi
  grep -Fq "$2" log
  [[ ! -e tools/unexpected ]]
  diff -qr expected 'old prefix'
}
reject 'missing archive' 'AXE_ARCHIVE is not a file'
echo broken > 'invalid archive'
reject 'invalid archive' 'Unexpected AXe checksum'
[[ $(< 'invalid archive') == broken ]]
echo "Passed offline installer checks."
