set -o pipefail
W=${3:-main}; mkdir -p /w/$W/lib; cd /w/$W; start=$(date +%s)
step() { echo "[$(( $(date +%s) - start )) s] $*"; }
[ -d Loom ] || git clone -q https://github.com/Asofwar/Loom Loom
cd Loom; git fetch -q origin "$1" && git checkout -q -f --detach "$2" || { echo "RESULT: checkout failed"; exit 1; }
git clean -fdq -e .build; step "commit $(git log -1 --format=%H)"
( cd Devkit/gpui; export CARGO_TARGET_DIR=/w/$W/cargo
  cargo rustc --release --locked --lib --crate-type cdylib --features capture -- -C link-arg=-Wl,-soname,libloom_gpui.so > /w/$W/lib.log 2>&1 && cp /w/$W/cargo/release/libloom_gpui.so /w/$W/lib/ ) || { step "RESULT: library failed"; tail -20 /w/$W/lib.log; exit 1; }
step "library built"
desktop() {
  export LOOM_HOST_LIBRARY=/w/$W/lib LD_LIBRARY_PATH=/w/$W/lib; cd /w/$W/Loom/Devkit/desktop
  swift build --build-tests --scratch-path /w/$W/build-desktop > /w/$W/desktop-build.log 2>&1 || { step "LoomDesktop build FAILED"; grep '^/.*error:' /w/$W/desktop-build.log | sort -u | head -20; return 1; }
  step "LoomDesktop tests built"
  swift test --skip-build --scratch-path /w/$W/build-desktop > /w/$W/desktop.log 2>&1; r=$?
  step "LoomDesktop exit $r: $(grep Executed /w/$W/desktop.log | tail -1)"; grep 'error:' /w/$W/desktop.log | sort -u | head -20; return $r
}
shared() {
  cd /w/$W/Loom; swift build --build-tests > /w/$W/shared-build.log 2>&1 || { step "shared build FAILED"; grep '^/.*error:' /w/$W/shared-build.log | sort -u | head -20; return 1; }
  step "shared tests built"; B=$(ls -d .build/debug/*.xctest | head -1)
  $B --list-tests 2>/dev/null | grep -E '^(LoomTests|LoomUIPortableTests)\.' | cut -d/ -f1 | sort -u > /w/$W/classes
  N=$(( $(nproc) / 2 )); [ $N -gt 8 ] && N=8; [ $N -lt 2 ] && N=2; pids=""; r=0
  rm -f /w/$W/shared-*.part; for i in $(seq 0 $((N-1))); do $B "$(awk -v i=$i -v n=$N 'NR%n==i' /w/$W/classes | paste -sd,)" > /w/$W/shared-$i.part 2>&1 & pids="$pids $!"; done
  for p in $pids; do wait $p || r=1; done
  step "shared exit $r: $(for f in /w/$W/shared-*.part; do grep -a Executed $f | tail -1; done | awk '{t+=$2; for(i=1;i<=NF;i++) if ($i ~ /^failure/) f+=$(i-1)} END {print t" tests, "f" failures"}')"
  grep -ah 'error:' /w/$W/shared-*.part | sort -u | head -20; return $r
}
desktop & a=$!; shared & b=$!; wait $a; ra=$?; wait $b; rb=$?
[ $ra = 0 ] && [ $rb = 0 ] && step "RESULT: all passed" || { step "RESULT: failures"; exit 1; }
