import json, sys, glob, re, statistics as st
folder, name = sys.argv[1:3]
runs = {}
for f in sorted(glob.glob(f"{folder}/{name}-*.json")):
    version = re.match(rf".*/{name}-\d+-(.+)\.json", f).group(1)
    for scene, s in json.load(open(f))["scenarios"].items():
        for r in s["perRun"]:
            for key in ("megaInstructions", "frameMs", "frameP95Ms", "gpuMs", "millijoules", "peakMegabytes"):
                if r.get(key) is not None:
                    runs.setdefault((scene, key), {}).setdefault(version, []).append(r[key])
keys = ["megaInstructions"] if name in ("quick", "all") else ["megaInstructions", "frameMs", "frameP95Ms", "gpuMs", "millijoules", "peakMegabytes"]
versions = list(dict.fromkeys(v for d in runs.values() for v in d))
order = open(folder + "/../probe/versions").read().split()
versions.sort(key=order.index)
print("| scene | track | " + " | ".join(versions) + " | change | spread |\n" + "| --- " * (len(versions) + 4) + "|")
for (scene, key), d in sorted(runs.items(), key=lambda i: (keys.index(i[0][1]) if i[0][1] in keys else 99, i[0][0])):
    if key not in keys or len(d) < 2:
        continue
    m = {v: st.median(d[v]) for v in versions if v in d}
    first = m[versions[0]] or 1e-9
    spread = (max(d[versions[0]]) - min(d[versions[0]])) / first * 100
    print(f"| {scene} | {key} | " + " | ".join(f"{m.get(v, 0):.3f}" for v in versions) + " | " + ", ".join(f"{(m[v] / first - 1) * 100:+.1f}%" for v in versions[1:] if v in m) + f" | {spread:.1f}% |")
