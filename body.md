Part of #1280.

Moves how chart series and axes are painted out of LoomUI (`ChartLayer.swift`, `ChartTextCache.swift`) into portable LoomCore, with tests that run on Linux. LoomDesktop now draws its charts from the shared `ChartPlotGeometry` and `ChartAxisLayout`, and its own copies are deleted.

- `ChartSeriesPaint`: line width, joins and caps, opacity while a series fades or a bar is highlighted, and the fill under area charts.
- `ChartAxisPaint`: which line color the grid and the baseline use, and which series colors the labels on each side take.
- `ChartAxisLabelLayout`: the space around an axis label and the place of its currency icon.
- `ChartPlotGeometry` is now public, so LoomDesktop can use it. LoomDesktop supplies its own path type, as LoomUI does with `CGPath`.

Click zoom, the error, loading and chart choice, hit areas, redraw checks and the crosshair are left to the people who claimed them.

**What changes in LoomDesktop**

- Axis labels move by about half a point, to the positions macOS uses.
- The preview of a grouped bar chart is scaled to the whole stack, as on macOS. Before, it was cut off at the top. #1620 has the same one-line fix in `chartPreview`, so whichever merges second needs a small rebase.

![Before on the left, after on the right](https://raw.githubusercontent.com/Asofwar/Loom/assets/charts-3/before-after.png)

**Tested**

- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools): `swift build --build-system native` builds LoomUI and LoomTools with no warnings in the chart files. 152 off-screen chart pictures and 136 tooltips are pixel-identical before and after. This ran on e1280170, before the last rebase; the LoomUI chart files haven't changed on main since. That Mac has no Metal compiler, so the shaders, which this branch doesn't touch, were not built.
- Linux, Swift 6.2.3: LoomTests and LoomUIPortableTests pass (2171 tests, 2 skipped), including 9 new ones. All 342 LoomDesktop tests pass, including a new one for the highlighted bars.
- LoomDesktop screenshots on Linux, before and after: 102 of charts and 34 with a preview below. I looked at line, area, percent, bar, TON and two-axis charts side by side, and only the changes listed above are visible. Pie and loading charts are byte-identical. These builds used a gpui library built from an earlier main, with two unrelated host functions (lift and swipe) stubbed.
- After the last rebase, onto 19003c2f, which doesn't touch the chart files: the package builds, 138 chart tests pass, and every LoomDesktop source file compiles. I didn't link LoomDesktop again, because my gpui library doesn't have the new glass functions yet. The Linux results above are from 972f9891.

**Not tested:** the test suites on macOS (no Xcode on that Mac), a build with Xcode 26.2, LoomDesktop on Windows, and frame time.
