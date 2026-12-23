Part of #1280.

Moves four more parts of the charts out of LoomUI (`ChartLayer.swift` and `ChartTextCache.swift`) into portable LoomCore, where they build and are tested on Linux and Windows. LoomDesktop now uses them instead of its own copies.

- `ChartScales`: the vertical scales for the visible data, aligned when there are two axes, and the ticks on both sides, including a second currency.
- `ChartPieLayout`: where each pie slice sits, how far the slice under the pointer moves out, and the place and font size of its label.
- `ChartColors`: the light and dark chart colors and the default series colors.
- `ChartCurrencyIcon`: the TON and Stars shapes.

`ChartLayer` keeps the layers and the drawing, and `ChartTextCache` keeps the text drawing. Click zoom, the error, loading and chart choice, the preview and the legend are left to the people who claimed them.

LoomDesktop's TON icon now uses the exact curves from macOS instead of rounded control points. Up to 23 pixels per screenshot change, by at most 2 of 255 levels.

**Tested**

- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools): `swift build --build-system native --target LoomUI` succeeds, with no warnings in the chart files. That Mac has no Metal compiler, so the shaders, which this branch doesn't touch, were not built.
- On the same Mac, the charts are drawn exactly as before: 152 off-screen pictures and 136 tooltips are pixel-identical with the old and new `ChartLayer.swift` and `ChartTextCache.swift` (19 chart setups, light and dark, four pointer positions each, with TON, Stars, two axes and loading).
- Linux, Swift 6.2.3: the package and LoomDesktop build, and 110 of 111 chart tests pass, including 16 new ones. The one failure, `ChartLegendInteractionTests.testSizingKeepsFallbackAndCallsTheSuppliedTextMetrics`, also fails on main without this change (24308feb). Before the rebase onto that commit, the full LoomTests and LoomUIPortableTests passed (1802 tests, 2 skipped).
- LoomDesktop on Linux: of 102 screenshots of charts under the pointer (every type, light and dark, glass and classic, default colors, loading), 96 are byte-identical to the parent commit. The other 6 are the TON charts described above.

**Not tested:** the test suites on macOS (no Xcode on that Mac), a build with Xcode 26.2, LoomDesktop on Windows, and frame time. I didn't run `arena duel`, because I found no bench that draws a chart.
