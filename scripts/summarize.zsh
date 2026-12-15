#!/bin/zsh
set -euo pipefail
export LC_ALL=C
[[ $# == 1 && -f $1 && -r $1 ]] || { print -u2 "Usage: $0 RECORDING.csv"; exit 2; }

awk -F, '
function fail(reason) {
  print FILENAME ":" NR ": " reason > "/dev/stderr"
  failed = 1
  exit 1
}
# Keep each sample set sorted. The system awk has no asort().
function add(key, value,    i) {
  for (i = ++size[key]; i > 1 && samples[key,i-1] > value; i--)
    samples[key,i] = samples[key,i-1]
  samples[key,i] = value
}
function median(key,    n) {
  n = size[key]
  return (samples[key,int((n+1)/2)] + samples[key,int((n+2)/2)]) / 2
}
{ sub(/\r$/, "") }
NR == 1 {
  if ($0 != "mode,round,step,read_ms,tap_ms,confirmed_ms,cycle_ms,polls") fail("invalid header")
  next
}
{
  if (NF != 8 || $1 !~ /^(direct|proxy)$/ || $2 !~ /^[1-9][0-9]?$/ || $3 !~ /^([0-9]|1[0-2])$/)
    fail("expected mode, round 1-99 and step 0-12 in an eight-field row")
  if (seen[$1,$2,$3]++) fail("duplicate step")
  if ($8 !~ /^[1-9][0-9]?$/ || $8 > 50) fail("expected 1-50 polls")
  for (i = 4; i <= 7; i++)
    if ($i !~ /^[0-9]+([.][0-9][0-9]?)?$/ || $i <= 0) fail("invalid time in column " i)
  # Times are independently rounded to hundredths of a millisecond.
  delta = $7 - $4 - $6
  if ($5 > $6 || delta < -0.011 || delta > 0.011) fail("inconsistent timings")
  if ($2 > rounds) rounds = $2
  if ($3 == 0) next
  for (i = 4; i <= 8; i++) add($1 SUBSEP i, $i + 0)
  elapsed[$1,$2] += $7
}
END {
  if (failed) exit 1
  if (!rounds) fail("no measurements")
  split("direct proxy", modes, " ")
  split("read tap confirmed cycle", names, " ")
  for (m = 1; m <= 2; m++)
    for (r = 1; r <= rounds; r++)
      for (s = 0; s <= 12; s++)
        if (!seen[modes[m],r,s]) fail("missing " modes[m] " round " r " step " s)

  for (m = 1; m <= 2; m++) {
    mode = modes[m]
    print mode
    for (i = 4; i <= 7; i++)
      printf "  %-10s %7.2f ms (median)\n", names[i-3], median(mode SUBSEP i)
    printf "  polls      %7g (median)\n", median(mode SUBSEP 8)
    for (r = 1; r <= rounds; r++) {
      add(mode, elapsed[mode,r])
      printf "  round %-3d %8.3f s\n", r, elapsed[mode,r] / 1000
    }
    printf "  round     %8.3f s (median)\n", median(mode) / 1000
  }
}' "${1:a}"
