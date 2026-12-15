#!/bin/zsh
# Runs alternating direct and proxy rounds against the FrameBench interaction app.
set -euo pipefail
cd ${0:a:h:h}
zmodload zsh/datetime
export LC_ALL=C
device=${1:?Pass the UDID of a dedicated 393x852 FrameBench simulator}
rounds=${2:-3}
proxy=${PROXY:-$PWD/.local/bin/axe-proxy}
export AXE_PROXY_AXE=${AXE_PROXY_AXE:-$PWD/.local/libexec/axe-proxy/axe}
[[ $rounds == <1-99> ]] || exit 2

measure() {
  local tool=$1 mode=$2 round=$3 tree n i j start tap sent end
  tree=$("$tool" describe-ui --udid "$device")
  [[ $tree == *FrameBench* && $tree == *'393, 852'* && $tree =~ 'Ready([0-9]+) in' ]] ||
    { echo 'Open FrameBench Interaction on a 393x852 simulator' >&2; return 1; }
  n=$match[1]
  for ((i=0; i<=12; ++i)); do
    start=$EPOCHREALTIME
    tree=$("$tool" describe-ui --udid "$device")
    [[ $tree == *FrameBench* && $tree == *"Ready$n in"* ]] || return 1
    tap=$EPOCHREALTIME
    "$tool" tap --udid "$device" -x 195 -y 105 >/dev/null
    sent=$EPOCHREALTIME
    (( ++n ))
    for ((j=1; j<=50; ++j)); do
      tree=$("$tool" describe-ui --udid "$device")
      end=$EPOCHREALTIME
      if [[ $tree == *"Ready$n in"* ]]; then
        printf '%s,%d,%d,%.2f,%.2f,%.2f,%.2f,%d\n' "$mode" "$round" "$i" \
          "$((1000*(tap-start)))" "$((1000*(sent-tap)))" "$((1000*(end-tap)))" "$((1000*(end-start)))" "$j"
        break
      fi
    done
    (( j<=50 )) || { echo "Unconfirmed step $i" >&2; return 1; }
  done
}
echo 'mode,round,step,read_ms,tap_ms,confirmed_ms,cycle_ms,polls'
for ((r=1; r<=rounds; ++r)); do
  if (( r % 2 )); then
    measure "$AXE_PROXY_AXE" direct "$r"
    measure "$proxy" proxy "$r"
  else
    measure "$proxy" proxy "$r"
    measure "$AXE_PROXY_AXE" direct "$r"
  fi
done
