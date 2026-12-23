#!/bin/bash
# Counts Core Animation commits per frame in LoomLayoutBench. Nothing is installed; no visible window, no sound.
set -u
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
OUT=$PWD/commit-check-out; rm -rf "$OUT"; mkdir -p "$OUT"
[ "$(df -g . | awk 'NR==2{print $4}')" -ge 5 ] || { echo "not enough disk"; exit 1; }
LOOM_BENCH=1 caffeinate -i xcrun swift build -c release --scratch-path .build/bench --product LoomLayoutBench > "$OUT/build.log" 2>&1 || { grep error: "$OUT/build.log" | sort -u | head -30; exit 3; }
B=$(LOOM_BENCH=1 xcrun swift build -c release --scratch-path .build/bench --show-bin-path)/LoomLayoutBench
export LOOM_BACKEND=ca LOOM_COMMIT_ONLY=1
SCENES=${SCENES:-chat-albums-loading chat-fling-live chat-glass-chrome chat-history-prepend chat-selection chatlist-animated-rows emoji-search-morph everything-window nested-cards player-morph-glass push-while-streaming theme-switch voice-playback modal-over-list chatlist-live media-viewer-morph}
caffeinate -i -w $$ &
xcrun clang -O2 -dynamiclib -fblocks -framework CoreFoundation -o "$OUT/libqueueprobe.dylib" queue-probe.c || exit 4
for r in ${PASSES-1 2 3}; do for s in $SCENES; do
  caffeinate -i "$B" --child --backend ca --scenario $s --runs 1 --json "$OUT/$s-$r.json" > /dev/null 2>> "$OUT/plain.err"
done; done
for s in $SCENES; do DYLD_INSERT_LIBRARIES="$OUT/libqueueprobe.dylib" LOOM_COMMIT_TRACE=1 "$B" --child --backend ca --scenario $s --runs 1 > /dev/null 2>> "$OUT/trace.log"; done
python3 - "$OUT" > "$OUT/counts.txt" <<'P'
import json,sys,glob,os,collections
d=collections.OrderedDict()
for f in sorted(glob.glob(sys.argv[1]+"/*.json")):
    for n,s in json.load(open(f))["scenarios"].items(): d.setdefault(n,[]).append(s["maxCommitsInFrame"])
print("commits in the worst frame, three untraced passes")
for n,v in d.items(): print("%-24s %s"%(n," ".join("%d"%x for x in v)))
P
{ grep "### QUEUE" "$OUT/trace.log" | sort | uniq -c; python3 commit-summary.py "$OUT/trace.log"; } > "$OUT/summary.txt"
cat "$OUT/counts.txt"; wc -c "$OUT/summary.txt"
