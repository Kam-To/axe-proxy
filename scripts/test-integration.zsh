#!/bin/zsh
set -euo pipefail
cd ${0:a:h:h}
pr=${PROXY:-$PWD/.build/release/axe-proxy}
temp=$(mktemp -d)
export AXE_PROXY_AXE="$temp/axe" AXE_PROXY_IDLE_SECONDS=2
install -m 755 Tests/mock-axe.zsh "$AXE_PROXY_AXE"
a=$(uuidgen)
b=$(uuidgen)
cleanup() {
  "$pr" proxy stop >/dev/null || true
  rm -rf -- "$temp"
}
trap cleanup EXIT
wait_for_stop() {
  local response
  for attempt in {1..60}; do
    response=$("$pr" proxy status "$@")
    if [[ $response == '[]' ]]; then return 0; fi
    sleep 0.1
  done
  echo "Timed out waiting for worker shutdown" >&2
  return 1
}
# A second copy of the proxy must not loop through execv.
cp "$pr" "$temp/other-proxy"
if AXE_PROXY_AXE="$temp/other-proxy" "$pr" --version 2>"$temp/error"; then exit 1; fi
grep -q 'Recursive AXe invocation' "$temp/error"
[[ $("$pr" batch --udid "$a") == "forwarded batch --udid $a" ]]
bad=00000000-0000-0000-0000-000000000000
pids=()
for i in {1..4}; do
  "$pr" describe-ui --udid "$bad" >"$temp/fallback$i" &
  pids+=($!)
done
for pid in $pids; do wait "$pid"; done
for i in {1..4}; do
  [[ $(<"$temp/fallback$i") == "forwarded describe-ui --udid $bad" ]]
done
pids=()
for i in {1..8}; do
  "$pr" tap -x 1 -y 1 --udid "$a" >"$temp/$i" &
  pids+=($!)
done
for pid in $pids; do wait "$pid"; done
[[ $(wc -l <"$temp/$a.starts") -eq 1 && $(wc -l <"$temp/$a.sent") -eq 8 ]]
# The worker was started in the repo. Capture from a different directory.
(
  cd "$temp"
  caller=$(pwd -P)
  [[ $("$pr" screenshot --udid "$a" --output "my shot.png" 2>err) == /mock/shot.png ]]
  [[ $(<err) == 'Screenshot saved to /mock/shot.png' ]]
  [[ $(tail -1 "$a.sent") == "'screenshot' '--output' '$caller/my shot.png'" ]]
  [[ $("$pr" --output json screenshot --udid "$a") == *'"path":"/mock/shot.png"'* ]]
  [[ $(tail -1 "$a.sent") == "'screenshot' '--output' '$caller'" ]]
  [[ $("$pr" record-video --udid "$a" --output video.mp4) == "forwarded record-video --udid $a --output video.mp4" ]]
  [[ $(wc -l <"$a.starts") -eq 1 && $(wc -l <"$a.sent") -eq 10 ]]
)
[[ $("$pr" describe-ui --udid "$b") == *ready* ]]
[[ $(wc -l <"$temp/$b.starts") -eq 1 ]]
if "$pr" tap --label crash --udid "$a" 2>"$temp/error"; then exit 1; fi
grep -q 'Outcome unknown' "$temp/error"
[[ $(grep -c crash "$temp/$a.sent") -eq 1 ]]
[[ $("$pr" describe-ui --udid "$a") == *ready* ]]
[[ $(wc -l <"$temp/$a.starts") -eq 2 ]]
"$pr" proxy status | grep -q '"failures":1'
"$pr" proxy stop "$a" >/dev/null
wait_for_stop "$a"
[[ $("$pr" proxy status "$b") == *"$b"* ]]
wait_for_stop
echo 'Passed fallback, concurrent startup, screenshots, recording passthrough, isolation, no replay, recovery, stop and idle expiry.'
