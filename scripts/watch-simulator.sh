#!/bin/bash
# Notes every ten seconds how busy the machine is while the UI tests run, and
# stops the app once it holds more memory than a phone would let it have. A
# simulator sets no such limit, and a machine that runs out of memory stops
# answering altogether: the job is cancelled at its limit and leaves no log.
set -u
log="${1:?Usage: watch-simulator.sh <log file>}"
limit_kb=$((4 * 1024 * 1024))

while true; do
  processes="$(ps -axo pid=,rss=,pcpu=,comm=)"
  {
    echo "$(date '+%H:%M:%S') load $(sysctl -n vm.loadavg) free memory $(memory_pressure -Q | awk '/free percentage/ {print $NF}')" \
      "swap $(sysctl -n vm.swapusage | awk '{print $6}') disk $(df -g / | awk 'END {print $4}') GB"
    # Path names can contain spaces: only the first three columns are split.
    sort -k2 -rn <<< "$processes" | head -5 | sed -E 's#^ *([0-9]+) +([0-9]+) +([0-9.]+) .*/#    pid \1 rss \2 KB cpu \3% #'
  } >> "$log"
  awk -v limit="$limit_kb" '/\/Prism\.app\/Prism$/ && $2 > limit {print $1}' <<< "$processes" | while read -r pid; do
    echo "    The app (pid $pid) holds more than 4 GB: sampled and stopped." >> "$log"
    sample "$pid" 3 -file "/tmp/playit-sample-$pid.txt" > /dev/null 2>&1
    kill -9 "$pid"
  done
  sleep 10
done
