Part of #1277, #1279 and #1280.

On an M1, glass that uses the lossy pyramid aborts the process. `lossyTexture` asked for lossy compression on every macOS 12.5+ system, and Metal stops with "the device does not support lossy compression" on GPUs older than Apple family 8. The texture is now compressed only where the GPU supports it; other GPUs keep an uncompressed texture of the same size.

The rest of the PR moves rules out of Mac-only files without changing what macOS shows:

| Issue | File | What changed |
| --- | --- | --- |
| #1277 | `MetalGlass.swift` | The crash fix. Size and cache key of lossy textures are in `MetalGlassLossyTexture` |
| #1277 | `GlassSegments.swift` | `updateMode`: when the lens turns on or off, and the pill's opacity under it, are in `LoomSelectionLensMode` |
| #1279 | `DocumentModal.swift` | `landingControl`: the choice between the source view and the region a closing modal returns to is in `ModalMorphOrigin.control` |
| #1280 | `ChartLayer.swift` | `showErrorState` and `showSkeletonState`: which layers an error, a loading chart and a plot show is in `ChartStage`, in place of separate lists in each branch |

**Apple import removed:** `LoomNavigation/ModalTransition.swift` no longer imports AppKit. It now only builds and plays the layer animation. The views it moves (the bubble, its shadow, the live content and its way back) are in `ModalMorphViews` in `NavigationController.swift`, which already imported AppKit. The public API is the same. The target now depends on `LoomCoreAnimationCA` on macOS for the Core Animation types.

**Checks**

- M1, macOS 27, Xcode 27.3: this commit builds with the LoomUI, LoomUIPortable and LoomNavigation tests.
- M1, the lossy texture change alone: of 47 glass tests, 28 passed and 19 crashed before it, and all 47 pass with it.
- The same changes on the previous `main` (63efc19c): the glass, navigation, modal, segmented control and chart tests pass on the M1, and the shared and LoomDesktop suites (1063 tests) pass on Linux. The rebase onto 633ae730 had no conflicts.
- Before and after on the M1, modal animation: 111 cases of opening, closing, cancelling and finishing in views and a window that is never shown. The dumps of views, layers and animations are identical. Retargeting halfway depends on the clock: the versions differ by up to 0.008 there, two runs of one version by up to 0.0065.
- Before and after on the M1, `ChartLayer`: for plot, loading and error and every change between them, layer visibility and frames are identical.
- New tests cover the texture size and key, the lens mode, the choice of the landing control, the chart stages and which content moves into the morph.

**Not checked:** GPUs of Apple family 8 and newer, where compression stays on as before. The modal animation in a window that is on screen; tests that show windows were left out of the Mac run.
