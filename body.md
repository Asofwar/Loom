Part of #1277 — legacy glass: appearance, tint, border, radius and key (`Sources/LoomUI/Portable/GlassLegacyPlan.swift`).
Part of #1279 — `placeholderLines` in LoomDesktop (`Devkit/desktop/Sources/LoomDesktop/Field.swift`).
Part of #1280 — one pie plot for LoomUI and LoomDesktop (`Sources/LoomCore/ChartPiePlot.swift`).
Part of #1282 — RadialProgress motion in LoomDesktop (`Devkit/desktop/Sources/LoomDesktop/RadialRing.swift`).
Part of #1283 — element capture: when the renderer is given back, and the alpha filter walk (`Sources/LoomCore/ElementCaptureState.swift`).
Part of #1278 — row motion without AppKit in LoomUI (`Sources/LoomUI/RowMotion.swift` is deleted).

## Key change

- **Glass (#1277).** `applyGlass` read the appearance, tint, border, radius and cache key inline. `LoomLegacyGlassMaterial` now resolves them without Core Animation. The radius rule is shared with `LoomGlassSpecPolicy`, and the light/dark rule with the glass segments.
- **Pie chart (#1280).** LoomUI and LoomDesktop each worked out slices, popped-out sectors and label positions. Both now draw the pieces that `ChartPiePlot` returns. LoomUI still rounds label positions down to whole points, as before.
- **Element capture (#1283).** `LoomCaptureRendererCache` decides which release request counts: only the latest one drops the renderer. This replaces the cancelled `DispatchWorkItem`. The search for morphing sublayers is generic over the layer type, so it is tested without Core Animation.
- **RadialProgress (#1282).** In LoomDesktop it used to jump from one state to the next. Now the arrow flows into the ring, the glyphs swap, progress glides, and the ring turns and fades by the model LoomUI uses. The model, the glyph drawing and the request rules move from `LoomUI/Portable` to `LoomCore`. Reduced motion is respected.
- **Placeholder (#1279).** An empty field's placeholder wraps onto up to n lines (0: as many as it needs), and the field keeps that height once it has text, as `text.md` describes. LoomUI doesn't implement this modifier yet, so this follows the docs, not macOS.
- **Row motion (#1278).** The plans are in `LoomCore`. The layer code is in `LoomCoreAnimationCA/HostedKeyframes.swift`, which already imports AppKit. `Sources/` has one AppKit import fewer, and none is added.
- **Build fix.** LoomDesktop didn't compile with Swift 6.2.3 on Linux after #2074 ("value of optional type 'Double?' must be unwrapped"). The value in `Painter.swift` now has an explicit type.

## Reason

These rules lived in macOS-only files, or in two copies. In `LoomCore` and `LoomUI/Portable` they are tested on Linux, and LoomDesktop draws by the same ones.

## Screenshot/video result (before/after)

RadialProgress in LoomDesktop, going from "download" to "fetching" at 70 %:

![RadialProgress before and after](https://raw.githubusercontent.com/Asofwar/Loom/9944ad2efd8830a9745bbbec43295f82b11af9c4/ring.png)

What macOS draws is meant to stay the same.

| Suite | Result |
| --- | --- |
| LoomDesktop, Linux, Swift 6.2.3 | 973 tests, 0 failures |
| Shared package, Linux, Swift 6.2.3 | 4,398 tests, 2 skipped, 1 failure: `FlatJSONEncodingTests.testFractionsKeepTheirShortestDecimalText`, which also fails on plain main |
| LoomUI and LoomTools, macOS 27.2.1, Swift 6.4.2 | both build |
| `RowMotionTests`, `HostedMotionTests`, `ProgressTests`, `CacheTests`, `PieChartTests`, `ChartRendererTests`, `LayerHelpersTests`, macOS | 83 tests, 0 failures |
| Chart pictures on macOS, main against this branch (all chart kinds, pie, zoomed pie, light and dark, hover) | 466 hashes, 0 differences |

The macOS tests ran without Xcode, on a small stand-in for XCTest.

The suites and pictures ran just before the last update of the branch. Since then the row motion code has moved to `HostedKeyframes.swift`, and main brought one commit to `LoomContextInk.swift`.

Limitations:

- Metal capture is not tested: 6 of the 7 tests in `ElementCaptureTests` skipped themselves on that Mac, most of them because they need the LoomUI shader library. The release rule and the alpha filter walk are covered by the Linux tests.
- The glass change is compiled on macOS and its rules are tested on Linux, but the drawn glass was not compared.
- LoomDesktop still doesn't draw RadialProgress's `cutout` and `badge`.
- The motion was looked at in LoomDesktop on Linux only, not on Windows.

## Confirmation

- [x] I confirm that I have tested the affected behavior and verified that it works properly, or verified the content and links for a documentation-only change.
