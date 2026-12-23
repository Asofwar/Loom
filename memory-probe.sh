#!/bin/bash
# Read-only memory probe of LoomLayoutBench on macOS. Nothing is installed; no visible window, no sound.
set -u
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
OUT=$PWD/memory-probe-out; rm -rf "$OUT"; mkdir -p "$OUT"
free() { df -g . | awk 'NR==2{print $4}'; }
[ "$(free)" -ge 7 ] || { echo "not enough disk"; exit 1; }
if [ ! -d Devkit/gpui/target/LoomGPUI.bundle ]; then
  cd Devkit/gpui; mkdir -p target/LoomGPUI.bundle/Contents/MacOS
  cat ../../libloom_gpui.a.xz.* | xz -d > target/libloom_gpui.a || python3 -c "
import lzma,glob
d=lzma.LZMADecompressor();o=open('target/libloom_gpui.a','wb')
for f in sorted(glob.glob('../../libloom_gpui.a.xz.*')): o.write(d.decompress(open(f,'rb').read()))"
  xcrun clang -O2 -c BridgeV2.c -o target/BridgeV2.o
  xcrun swiftc -D DEBUG -O -emit-library -import-objc-header Bridge.h Bridge.swift BridgeV2.swift target/BridgeV2.o target/libloom_gpui.a \
    -Xlinker -dead_strip -framework Metal -framework CoreVideo -framework CoreGraphics -framework QuartzCore -framework AppKit \
    -o target/LoomGPUI.bundle/Contents/MacOS/LoomGPUI || exit 2
  cp Info.plist target/LoomGPUI.bundle/Contents/; codesign --force --sign - target/LoomGPUI.bundle
  cd ../..
fi
LOOM_BENCH=1 caffeinate -i xcrun swift build -c release --scratch-path .build/bench --product LoomLayoutBench > "$OUT/build.log" 2>&1 || { grep error: "$OUT/build.log" | head; exit 3; }
B=$(LOOM_BENCH=1 xcrun swift build -c release --scratch-path .build/bench --show-bin-path)/LoomLayoutBench
export LOOM_GPUI_BUNDLE=$PWD/Devkit/gpui/target/LoomGPUI.bundle
for s in chatlist-hover-sweep sticker-grid-fling chat-fling-live; do for b in ca gpui; do
  LOOM_BACKEND=$b "$B" --child --backend $b --scenario $s --loop 25 > "$OUT/$s-$b.log" 2>&1 & P=$!
  sleep 14
  footprint -p $P > "$OUT/$s-$b.footprint" 2>&1
  vmmap --summary $P > "$OUT/$s-$b.vmmap" 2>&1
  [ $s = chatlist-hover-sweep ] && { vmmap $P > "$OUT/$s-$b.regions" 2>&1; heap -s $P 2>/dev/null | head -60 > "$OUT/$s-$b.heap"; }
  wait $P
done; done
for b in ca gpui; do LOOM_BACKEND=$b "$B" --backend $b --runs 3 --scenario chatlist-hover-sweep,sticker-grid-fling,chat-fling-live --json "$OUT/$b.json" > "$OUT/$b.txt" 2>&1; done
sw_vers > "$OUT/system"; sysctl -n machdep.cpu.brand_string >> "$OUT/system"
tar czf memory-probe-out.tgz memory-probe-out; ls -la memory-probe-out.tgz
