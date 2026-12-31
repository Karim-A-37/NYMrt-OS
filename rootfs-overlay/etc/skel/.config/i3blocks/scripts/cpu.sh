#!/usr/bin/env bash
set -euo pipefail
read -r _ u1 n1 s1 i1 w1 q1 sq1 _ < /proc/stat
sleep 0.2
read -r _ u2 n2 s2 i2 w2 q2 sq2 _ < /proc/stat
idle1=$((i1 + w1))
idle2=$((i2 + w2))
tot1=$((u1 + n1 + s1 + i1 + w1 + q1 + sq1))
tot2=$((u2 + n2 + s2 + i2 + w2 + q2 + sq2))
dt=$((tot2 - tot1))
di=$((idle2 - idle1))
if (( dt > 0 )); then
  printf "%d%%\n" $(( (100 * (dt - di)) / dt ))
else
  echo "0%"
fi
