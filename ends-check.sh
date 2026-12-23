#!/bin/bash
# Compares pictures of LoomLayoutBench before and after a change and runs LoomUI tests. Nothing is installed; no visible window, no sound.
set -u
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
HEAD=48c3a19fc72626c4a048d6a5426cb604b66f894f
BASE=6be5e51e483f3e567c8a3404af7fd876d41b3910
OUT=$PWD/ends-check-out; mkdir -p "$OUT"
caffeinate -i -w $$ &
SCENES=${SCENES:-chat-albums-loading chat-fling-live chat-glass-chrome chat-history-prepend chat-selection chatlist-animated-rows chatlist-live emoji-search-morph everything-window media-viewer-morph modal-over-list nested-cards player-morph-glass push-while-streaming theme-switch voice-playback}
bench() {
  git checkout -q --detach "$2" || exit 2
  LOOM_BENCH=1 xcrun swift build -c release --scratch-path .build/bench --product LoomLayoutBench > "$OUT/build-$1.log" 2>&1 || { echo "BUILD $1 FAILED"; grep error: "$OUT/build-$1.log" | sort -u | head -40; exit 3; }
  B=$(LOOM_BENCH=1 xcrun swift build -c release --scratch-path .build/bench --show-bin-path)/LoomLayoutBench
  for s in $SCENES; do
    for r in $3; do LOOM_BACKEND=ca "$B" --child --backend ca --scenario $s --runs 1 --snapshots "$OUT/pictures/$1-$r" --json "$OUT/$1-$r-$s.json" > /dev/null 2>> "$OUT/$1.err"; done
  done
}
case "${1:-all}" in
tests|all)
  git checkout -q --detach $HEAD || exit 2
  xcrun swift test --scratch-path .build/tests --filter "${TESTS:-InterfaceScaleTests|TextMorphTests|RippleTests|FrameCommitTests|ScrollFrameCommitTests|RetiringBlurExitTests|RetirementFrameTests|KeyedExitMoveTests|MatchedExitTests|TransitionStagingTests|NativeControlRetireTests|MetalGlassTests|SegmentsWidthTests|SlideTransitionTests|LayerAnimatorTests|LazyRowResourceTests|ThemeSwitchCostTests|StoryRingTests|LayerTransactionTests|FrameClockTests|VoiceBlob}" > "$OUT/tests.log" 2>&1
  echo "TESTS exit $?"; grep -E 'error:|Executed .* tests|Fatal|crash' "$OUT/tests.log" | sort -u | head -60 ;;
esac
case "${1:-all}" in
pictures|all)
  rm -rf "$OUT/pictures"
  bench head $HEAD "1"; bench base $BASE "1 2"
  python3 - "$OUT" <<'P'
import sys,pathlib,hashlib,json,glob
o=pathlib.Path(sys.argv[1])
def take(n):
    d=o/"pictures"/n
    return {str(f.relative_to(d)):hashlib.sha256(f.read_bytes()).hexdigest() for f in d.rglob("*.png")}
h,b,c=take("head-1"),take("base-1"),take("base-2")
print("pictures: head %d, base %d; base differs from itself in %d"%(len(h),len(b),sum(b[k]!=c.get(k) for k in b)))
print("CHANGED:",[k for k in sorted(b) if k in h and h[k] not in (b[k],c.get(k))])
print("missing:",sorted(set(b)^set(h)))
keys=["maxCommitsInFrame","commitsPerFrame"]
for side in("base-1","base-2","head-1"):
    for f in sorted(glob.glob(str(o/(side+"-*.json")))):
        for n,s in json.load(open(f))["scenarios"].items(): print(side,n,*[f"{k}={s.get(k)}" for k in keys],"cpu",s.get("cpuMs"),"mem",{k:v for k,v in s.items() if "egabytes" in k})
P
esac
