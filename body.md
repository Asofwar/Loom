Part of #1280.

LoomDesktop drew `PieChart` as a plain progress ring, without slices, labels or hover. It now draws the chart from the same model as macOS.

**Moved from LoomUI to LoomCore**

- `PieChartModel` and `PieChartSimulation`, with their tests.
- The count-up, hover animation, slice layout and `items` parsing that lived inside LoomUI's `PieChart.swift`. They are now `PieChartCountUp`, `PieChartHover`, `PieChartLayout.sectors` and `PieChartModel.items`, and the copies in `PieChart.swift` are deleted. Its Core Animation drawing stays.

**What LoomDesktop gains**, following `specialised.md`:

- Slices with the darker edges, the border and percent labels, and the total in the center, shrunk to fit. The total rolls when it changes, and the counts count up.
- Hovering a slice shrinks the others and fades in its `badge`. A click runs `.onChange` with the item's id and hides the badge.
- `particle:` images drift outward inside their slice.
- With reduced motion, the counts and total change at once and particles stand still.

Two differences from macOS remain: the badge bubble is a nearly opaque card without blur, and a particle disappears when it touches the slice's edge instead of being clipped by it.

![Before and after](https://raw.githubusercontent.com/Asofwar/Loom/assets/pie-chart/pie-chart.png)

`FireTimer`, which I named in the same claim, is not in this PR.

**Tested**

- Linux, Swift 6.2.3, on the current commit (on top of 7bfdc79c): the package and LoomDesktop build. All 627 LoomDesktop tests pass, 6 of them new, and so do the 12 shared pie chart tests.
- Linux, all of LoomTests and LoomUIPortableTests, before the last rebases (on top of 26425f43): no failures.
- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools), before the last rebases: `swift build --build-system native` builds LoomUI, LoomTools and LoomGalleryDemos. The 11 tests in `Tests/LoomUITests/PieChartTests.swift` pass with and without this change. That Mac has no Xcode, so they ran through a small stand-in for XCTest.
- The screenshots are from LoomDesktop on Linux, taken before the last rebases.

**Not tested:** the other macOS test suites, a build with Xcode 26.2, and LoomDesktop on Windows.
