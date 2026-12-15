#!/bin/zsh
set -euo pipefail
input=${1:a}
cd ${0:a:h:h}
[[ -s "$input" ]] || exit 2
for mode in direct proxy; do
  echo "$mode"
  for field in 4 5 6 7; do
    awk -F, -v m="$mode" -v f="$field" '$1==m && $3>0 {print $f}' "$input" | sort -n |
      awk -v f="$field" '{a[NR]=$1} END {
        if(!NR || NR%12) exit 1
        split("read tap confirmed cycle", names)
        printf "  %-10s %7.2f ms (median)\n", names[f-3], (a[NR/2]+a[NR/2+1])/2
      }'
  done
  awk -F, -v m="$mode" '$1==m && $3>0 { t[$2]+=$7; n[$2]++ }
    END { for (i in t) { if(n[i]!=12) exit 1; printf "  round %d    %.3f s\n",i,t[i]/1000 } }' "$input" | sort
done
