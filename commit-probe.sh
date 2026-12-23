#!/bin/bash
# Counts Core Animation commits per frame in LoomLayoutBench. Nothing is installed; no visible window, no sound.
set -u
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
OUT=$PWD/commit-probe-out; rm -rf "$OUT"; mkdir -p "$OUT"
[ "$(df -g . | awk 'NR==2{print $4}')" -ge 5 ] || { echo "not enough disk"; exit 1; }
LOOM_BENCH=1 caffeinate -i xcrun swift build -c release --scratch-path .build/bench --product LoomLayoutBench > "$OUT/build.log" 2>&1 || { grep error: "$OUT/build.log" | sort -u | head -30; exit 3; }
B=$(LOOM_BENCH=1 xcrun swift build -c release --scratch-path .build/bench --show-bin-path)/LoomLayoutBench
export LOOM_BACKEND=ca LOOM_COMMIT_ONLY=1
SCENES=${SCENES:-chat-albums-loading chat-fling-live chat-glass-chrome chat-history-prepend chat-selection chatlist-animated-rows emoji-search-morph everything-window nested-cards player-morph-glass push-while-streaming theme-switch voice-playback modal-over-list}
LOOM_COMMIT_TRACE=1 LOOM_COMMIT_OBSERVERS=1 "$B" --child --backend ca --scenario nested-cards --runs 1 > /dev/null 2> "$OUT/observers.log"
sed -n '/### RUNLOOP/,/### END/p' "$OUT/observers.log" | grep -oE 'CFRunLoopObserver .*activities = 0x[0-9a-f]+.*order = -?[0-9]+, callout = [^,]*' | sed -E 's/0x[0-9a-f]{6,}//g' | sort -u > "$OUT/observers.txt"
for s in $SCENES; do LOOM_COMMIT_TRACE=1 caffeinate -i "$B" --child --backend ca --scenario $s --runs 1 > /dev/null 2>> "$OUT/trace.log"; echo "$s exit $?" >> "$OUT/exit.txt"; done
python3 commit-summary.py "$OUT/trace.log" > "$OUT/summary.txt"
cat "$OUT/exit.txt" "$OUT/observers.txt"; wc -c "$OUT/summary.txt"
