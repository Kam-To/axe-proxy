#!/bin/zsh
set -euo pipefail
cd ${0:a:h}
if [[ $1 != serve ]]; then
  print -r -- "forwarded $*"
  exit 0
fi
device=$3
if [[ $device == 00000000-0000-0000-0000-000000000000 ]]; then
  sleep 0.2
  exit 2
fi
echo "$$" >> "$PWD/$device.starts"
printf '{"data":{"result":{"ready":true,"udid":"%s"}}}\n' "$device"
while IFS= read -r line; do
  print -r -- "$line" >> "$PWD/$device.sent"
  [[ $line != *crash* ]] || exit 9
  case $line in
    *screenshot*) echo '{"command":"screenshot","didError":false,"data":{"result":{"path":"/mock/shot.png"}}}' ;;
    *describe-ui*) echo '{"command":"describe-ui","didError":false,"data":{"result":[{"AXLabel":"ready"}]}}' ;;
    *tap*) echo '{"command":"tap","didError":false,"data":{"messages":["tapped"]}}' ;;
    *) exit 10 ;;
  esac
done
# Allow status probes to race with the worker waiting for Serve to shut down.
sleep 0.15
