Part of #1279, #1277, #1280 and #1282.

This moves the rules behind modal sources, glass presses, the chart preview and theme identity out of Mac-only code. What macOS shows doesn't change.

| Issue | File | What changed |
| --- | --- | --- |
| #1279 | `ModalContext.swift` | The context a modal opens from, its snapshot and its owner work with `LoomHost` instead of `NSView`. When a snapshot expires is in `ModalMorphSource` |
| #1277 | `GlassGroup.swift` | `pressPlacedGlassMembers` and `springGlassPlacement`: which members a press moves, which of their layers spring, and the spring itself are in `LoomGlassMemberPress` |
| #1280 | `ChartPreviewLayer.swift` | `updateChromeStyle`: corner radius and tint of the glass and classic styles are in `LoomChartPreviewChromePlan` |
| #1282 | `Theme.swift` | `identity`, `samePalette` and `sameFonts`: how a theme is hashed and compared is in `LoomThemeIdentity` and `LoomThemePalette` |

**Apple import removed:** `LoomUI/ModalContext.swift` no longer imports AppKit. The parts that need views and windows moved to files that already imported it: `LoomModalOverlayPresentation` (as it is on `main` after #2176), the current source view and the beep to `Modal.swift`, and the interaction anchors to `Interaction.swift`. Callers that pass an `NSView` compile as before.

**Checks**

On this commit, rebased onto 360228e3:

- M1, macOS 27, Xcode 27.3: LoomUI, LoomTools, loombench and the test targets build. LoomUIPortableTests (2479) and LoomNavigationTests (51) pass.
- Linux: LoomDesktop (1140) passes.

On the version before the rebase, on 2ec4a385. The only conflict was `LoomModalOverlayPresentation`, which now has the code from `main`:

- M1, LoomUITests: 3922 tests were run with windows kept from showing. The same 29 fail with the same lines on 2ec4a385 without this change, 23 of them only because their window couldn't show.
- M1, before and after: `controlImage`, `snapshotImage`, `controlShape` and `InteractionContentAnchor` give identical results for 24 kinds of view, with and without a window that is never shown.
- Linux: the shared suites (5104) and nine other suites (532) pass.

New tests cover the glass press rules and spring, the preview style, a source of any object type, and theme identity: that it doesn't depend on order, that every input changes it, and how two themes are compared.

**Not checked:** 76 LoomUITests that put a window on screen, a real screen capture of a window in `controlImage` (the request was compared instead), and GPUs newer than the M1.
