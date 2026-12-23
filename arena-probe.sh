#!/bin/bash
# Compares versions of the GPUI library with LoomLayoutBench on macOS. Installs nothing, changes no setting.
set -u
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
OUT=$PWD/arena-probe-out; rm -rf "$OUT"; mkdir -p "$OUT"
say() { echo "$(date +%T) $*" | tee -a "$OUT/steps"; }
[ "$(df -g . | awk 'NR==2{print $4}')" -ge 5 ] || { echo "not enough disk"; exit 1; }
unxz_to() { cat "$1".* | xz -d > "$2" 2>/dev/null || python3 -c "
import lzma,glob,sys
d=lzma.LZMADecompressor();o=open(sys.argv[2],'wb')
for f in sorted(glob.glob(sys.argv[1]+'.*')): o.write(d.decompress(open(f,'rb').read()))" "$1" "$2"; }
VERSIONS=$(cat probe/versions)
FIRST=${VERSIONS%% *}
cd Devkit/gpui; mkdir -p target
xcrun clang -O2 -c BridgeV2.c -o target/BridgeV2.o
for v in $VERSIONS; do
  B=target/probe-$v/LoomGPUI.bundle/Contents; rm -rf target/probe-$v; mkdir -p $B/MacOS
  unxz_to ../../probe/$v.a.xz target/$v.a
  xcrun swiftc -D DEBUG -O -emit-library -import-objc-header Bridge.h Bridge.swift BridgeV2.swift target/BridgeV2.o target/$v.a \
    -Xlinker -dead_strip -framework Metal -framework CoreVideo -framework CoreGraphics -framework QuartzCore -framework AppKit \
    -o $B/MacOS/LoomGPUI > "$OUT/bundle-$v.log" 2>&1 || { tail -5 "$OUT/bundle-$v.log"; exit 2; }
  cp Info.plist $B/; codesign --force --sign - target/probe-$v/LoomGPUI.bundle 2>/dev/null; rm target/$v.a
done
cd ../..
say bundles ready
LOOM_BENCH=1 caffeinate -i xcrun swift build -c release --scratch-path .build/bench --product LoomLayoutBench > "$OUT/build.log" 2>&1 || { grep error: "$OUT/build.log" | head; exit 3; }
B=$(LOOM_BENCH=1 xcrun swift build -c release --scratch-path .build/bench --show-bin-path)/LoomLayoutBench
say bench built
gpui() { v=$1; shift; LOOM_GPUI_BUNDLE=$PWD/Devkit/gpui/target/probe-$v/LoomGPUI.bundle caffeinate -i "$B" --backend gpui "$@"; }
turns() { name=$1; shift; back=$(echo $VERSIONS | tr ' ' '\n' | tail -r); n=0
  for v in $VERSIONS $back; do n=$((n+1)); gpui $v "$@" --json "$OUT/$name-$n-$v.json" > "$OUT/$name-$n-$v.txt" 2>&1; done; }
CHATS=chat-selection,chat-fling-live,chat-stream-burst,chat-rich-text,chat-albums-loading
turns quick --unpaced --runs 3 --scenario $CHATS
python3 probe/summary.py "$OUT" quick | tee "$OUT/quick.md"
say quick instructions done
mkdir -p target-probe; unxz_to probe/tests.tar.xz target-probe/tests.tar && tar xf target-probe/tests.tar -C target-probe && rm target-probe/tests.tar
T=$(ls -d "$PWD"/target-probe/testlink-* | head -1)
( cd "$T" && xcrun clang @args -o tests ) > "$OUT/tests-link.log" 2>&1 && ( cd Devkit/gpui && "$T/tests" v2:: --test-threads 1 > "$OUT/tests.log" 2>&1; tail -4 "$OUT/tests.log" )
rm -rf target-probe
say renderer tests done
for take in $FIRST $FIRST-again $VERSIONS; do
  [ -d "$OUT/shots-$take" ] || gpui ${take%-again} --unpaced --runs 1 --scenario $CHATS --snapshots "$OUT/shots-$take" > /dev/null 2>&1; done
for v in $FIRST-again $VERSIONS; do diff -rq "$OUT/shots-$FIRST" "$OUT/shots-$v" > "$OUT/shots-$v.diff"; echo "$v: $(find "$OUT/shots-$v" -name '*.png' | wc -l) pictures, $(wc -l < "$OUT/shots-$v.diff") differ from $FIRST" | tee -a "$OUT/shots.txt"; done
say pictures done
turns paced --runs 5 --scenario chat-selection,chat-fling-live
python3 probe/summary.py "$OUT" paced | tee "$OUT/paced.md"
say paced runs done
LAST=${VERSIONS##* }
for v in $FIRST $LAST; do gpui $v --unpaced --runs 2 --json "$OUT/all-1-$v.json" > "$OUT/all-$v.txt" 2>&1; done
python3 probe/summary.py "$OUT" all | tee "$OUT/all.md"
say all scenes done
for b in gpui ca; do
  LOOM_BACKEND=$b LOOM_GPUI_BUNDLE=$PWD/Devkit/gpui/target/probe-$LAST/LoomGPUI.bundle "$B" --child --backend $b --scenario chat-selection --loop 14 > /dev/null 2>&1 & P=$!
  sleep 5; sample $P 6 -mayDie -file "$OUT/sample-$b.txt" > /dev/null 2>&1; wait $P; done
LOOM_BACKEND=ca caffeinate -i "$B" --backend ca --runs 3 --scenario chat-selection,chat-fling-live --json "$OUT/ca.json" > "$OUT/ca.txt" 2>&1
sysctl -n machdep.cpu.brand_string > "$OUT/system"; sw_vers >> "$OUT/system"; uptime >> "$OUT/system"
find "$OUT" -name '*.png' -delete
say done
tar czf arena-probe-out.tgz arena-probe-out; ls -la arena-probe-out.tgz
