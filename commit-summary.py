import re, sys, subprocess, collections
text = open(sys.argv[1], errors="replace").read()
text = subprocess.run(["xcrun", "swift-demangle", "-compact"], input=text, capture_output=True, text=True).stdout or text
text = subprocess.run(["c++filt", "-_"] if "__ZN" in text else ["c++filt"], input=text, capture_output=True, text=True).stdout or text
SKIP = re.compile(r"CommitTrace|CommitProbe|metered|thunk for|_CF|__CF|CFRunLoop|libdispatch|dyld|libobjc")
def frame(line):
    if re.match(r"[\w.+-]+: ", line): return line.strip()[:400]
    m = re.match(r"\s*\d+\s+(\S+)\s+0x[0-9a-f]+\s+(.*?)(?: \+ \d+)?$", line)
    return (m.group(1) + ": " + m.group(2))[:150] if m else line.strip()[:150]
scenes = collections.OrderedDict()
for block in re.split(r"(?m)^=== ", text)[1:]:
    head, _, body = block.partition("\n")
    m = re.match(r"(\S+) frame (\d+) commits (\d+) at ([\d.]+)", head)
    if not m: continue
    entries = []
    for e in re.split(r"(?m)^-- ", body)[1:]:
        kind, _, rest = e.partition("\n")
        frames = [frame(l) for l in rest.splitlines() if l.strip()]
        entries.append((re.sub(r" at [\d.]+ ms", "", kind), tuple(f for f in frames if kind.startswith(('quartz', 'callouts')) or not SKIP.search(f))[:40 if kind.startswith(('blocks', 'implicit')) else 16]))
    scenes.setdefault(m[1], []).append((int(m[2]), int(m[3]), float(m[4]), tuple(entries)))
stacks = {}
def ident(entry):
    return stacks.setdefault(entry, "S%d" % (len(stacks) + 1))
for name, frames in scenes.items():
    groups = collections.OrderedDict()
    kit, ran, quartz, calls, ends, done = [collections.Counter() for _ in range(6)]
    for number, commits, at, entries in frames:
        for e in entries:
            if e[0].startswith("appkit"): kit[ident(e)] += 1
            if e[0].startswith("blocks"):
                for b in set(e[1]): ran[b] += 1
            if e[0].startswith("completion"): done[ident(e)] += 1
            if e[0].startswith("ended"): ends[ident(e)] += 1
            if e[0].startswith("quartz"): quartz[ident(e)] += 1
            if e[0].startswith("callouts"):
                for b in set(e[1]): calls[b] += 1
        entries = [e for e in entries if not e[0].startswith(("appkit", "blocks", "quartz", "callouts", "ended", "completion"))]
        groups.setdefault(tuple(ident(e) for e in entries), []).append((number, at))
    print(f"\n{name}: worst {max(f[1] for f in frames)}, {len(frames)} frames above 1")
    for ids, where in sorted(groups.items(), key=lambda g: -len(g[1]))[:6]:
        print("  %4d x %s  e.g. frame %s" % (len(where), " + ".join(ids), ", ".join("%d (%.2f s)" % w for w in where[:4])))
    if done: print("    COMPLETION BLOCKS that ran: " + ", ".join(f"{k} x{n}" for k, n in done.most_common(12)))
    if ends: print("    animations that ended just before: " + ", ".join(f"{k} x{n}" for k, n in ends.most_common(14)))
    if quartz: print("    QuartzCore work after the flush: " + ", ".join(f"{k} x{n}" for k, n in quartz.most_common(12)))
    for k, n in calls.most_common(6): print(f"    run loop callout x{n}: {k[:300]}")
    if ran: print("    main-queue blocks after the flush: " + ", ".join(f"{k} x{n}" for k, n in ran.most_common(12)))
    if kit: print("    AppKit calls in those frames: " + ", ".join(f"{k} x{n}" for k, n in kit.most_common(10)))
print("\nSTACKS (innermost first)")
for (kind, frames), name in stacks.items():
    print(f"{name} [{kind}]")
    for f in frames: print("    " + f)
