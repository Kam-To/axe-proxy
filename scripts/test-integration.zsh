#!/bin/zsh
set -euo pipefail
cd ${0:a:h:h}
pr=${PROXY:-$PWD/.build/release/axe-proxy}
temp=$(mktemp -d)
export AXE_PROXY_AXE="$temp/axe" AXE_PROXY_IDLE_SECONDS=2
install -m 755 Tests/mock-axe.zsh "$AXE_PROXY_AXE"
a=$(uuidgen)
b=$(uuidgen)
trap '"$pr" proxy stop >/dev/null || true' EXIT
[[ $("$pr" batch --udid "$a") == "forwarded batch --udid $a" ]]
[[ $("$pr" describe-ui --udid 00000000-0000-0000-0000-000000000000) == forwarded* ]]
pids=()
for i in {1..8}; do
  "$pr" tap -x 1 -y 1 --udid "$a" >"$temp/$i" &
  pids+=($!)
done
for pid in $pids; do wait "$pid"; done
[[ $(wc -l <"$temp/$a.starts") -eq 1 && $(wc -l <"$temp/$a.sent") -eq 8 ]]
[[ $("$pr" describe-ui --udid "$b") == *ready* ]]
[[ $(wc -l <"$temp/$b.starts") -eq 1 ]]
if "$pr" tap --label crash --udid "$a" 2>"$temp/error"; then exit 1; fi
grep -q 'Outcome unknown' "$temp/error"
[[ $(grep -c crash "$temp/$a.sent") -eq 1 ]]
[[ $("$pr" describe-ui --udid "$a") == *ready* ]]
[[ $(wc -l <"$temp/$a.starts") -eq 2 ]]
"$pr" proxy status | grep -q '"failures":1'
"$pr" proxy stop "$a" >/dev/null
sleep 0.3
[[ $("$pr" proxy status "$a") == '[]' && $("$pr" proxy status "$b") == *"$b"* ]]
sleep 2.1
[[ $("$pr" proxy status) == '[]' ]]
echo 'Passed fallback, concurrent startup, isolation, no replay, recovery, stop and idle expiry.'
