#!/bin/bash
# guet.sh <dossier déposé par le test> <dossier publié> : si le robot n'écrit plus rien depuis 75 secondes, note tout de suite ce que font le
# téléphone et le Mac. Sans cela, quand le Mac est perdu, on ne sait jamais pourquoi. Deux relevés au plus par essai.
DIRECT=$1 S=$2
borne() { perl -e 'alarm shift; exec @ARGV' "$@"; }
for n in 1 2; do
  while true; do
    sleep 10; dernier=$(ls -t "$DIRECT" 2>/dev/null | head -1); [ -n "$dernier" ] || continue
    age=$(( $(date +%s) - $(stat -f %m "$DIRECT/$dernier") )); [ "$age" -gt 75 ] && break
  done
  R="$S/blocage-$n"; mkdir -p "$R"
  { date -u +%H:%M:%S; echo "rien depuis $age secondes, dernier fichier : $dernier"; ps -Ao pid,ppid,pgid,state,pcpu,pmem,etime,comm -r | cut -c1-170 | head -70; echo; echo "En pause :"; ps -Ao pid,pgid,state,comm | awk '$3 ~ /T/' | cut -c1-150; } > "$R/programmes.txt"
  for p in SpringBoard MobileSafari backboardd WindowServer SimRenderServer SimMetalHost testmanagerd EssaiUITests-Runner; do
    pid=$(pgrep -x "$p" | head -1); [ -n "$pid" ] && borne 25 sudo -n sample "$pid" 1 -mayDie 2>/dev/null | head -260 | cut -c1-220 > "$R/$p.txt"
  done
  borne 45 log show --last 4m --style compact --predicate 'process == "kernel" OR process == "WindowServer" OR process == "watchdogd" OR eventMessage CONTAINS[c] "gpu"' 2>/dev/null | tail -250 | cut -c1-260 > "$R/journal-du-mac.txt"
  sleep 60
done
