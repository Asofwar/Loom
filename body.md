Part of #1280.

Charts in LoomDesktop jumped to every new state. They now move the way they do on macOS, with the same shared motion code.

**What LoomDesktop gains**

- Hiding or showing a series fades it, and the scale and axis labels glide to their new range. The same goes for a new `range`, a zoom step and changed data.
- Dragging the preview moves the plot with the pointer, while the vertical scale glides after it.
- A hovered pie slice slides out and back.
- Clicking the last visible legend chip shakes it, as on macOS. Until now nothing happened.
- With `animate: false` or reduced motion, everything changes at once.
- A chart that shows an error now takes the same height as on macOS.

**Moved from LoomUI to LoomCore**, with their tests: `ChartInteractiveModel` with `ChartSiblings`, `ChartLegendState`, and `ChartLegendChipLayout` with the values of the shake. LoomDesktop's own copies of the legend rules, the range and visibility state and the search for neighbouring charts are deleted. LoomUI uses the same code from its new place, so macOS behaves as before. `ChartLegendChipLayout` keeps its whole public API and LoomUI re-exports it, so code with only `import LoomUI` still compiles. `ChartLegendChipLayoutTests` stays in LoomUIPortableTests, unchanged, and checks that.

`Sources/LoomTools/Inspector/DevInspectorServer.swift` no longer imports Darwin.

One difference from macOS remains: opening or closing a pie zoom, and the end of loading, still switch without the short cross-fade.

![Hiding a series, before and after](https://raw.githubusercontent.com/Asofwar/Loom/68219e0873f1ab1126a347cd55c4ff62b4f66afb/chart-motion.png)

**Tested**

- Linux, Swift 6.2.3, on the current commit (on top of 878de1cf): LoomDesktop and the package's tests build. All 772 LoomDesktop tests pass, 9 of them new, and so do the 225 shared chart tests. The rest of LoomTests and LoomUIPortableTests passes too, except `FormatBuiltinTests`: it crashes in my container in `FormatBuiltins.swift` (line 162), which this pull request doesn't touch.
- LoomDesktop screenshots on Linux, on an earlier base (a7acbae4): a chart at rest and a hovered chart are identical to main, byte for byte.
- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools), on the current commit: LoomUI, LoomTools and LoomGalleryDemos build with `--build-system native`. `ChartRendererTests`, `PieChartTests`, `LayerHelpersTests` and four shared chart files pass, among them `ChartLegendChipLayoutTests` with plain `import LoomUI`. That Mac has no Xcode, so they ran through a small stand-in for XCTest.

**Not tested:** the other macOS test suites, a build with Xcode 26.2, and LoomDesktop on Windows.
