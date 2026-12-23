Part of #1279, #1277, #1280 and #1282.

This moves the rules behind modal sources, glass presses, the chart preview and theme identity out of Mac-only code. What macOS shows doesn't change.

| Issue | File | What changed |
| --- | --- | --- |
| #1279 | `ModalContext.swift` | The context a modal opens from, its snapshot and its owner work with `LoomHost` instead of `NSView`. When a snapshot expires is in `ModalMorphSource` |
| #1277 | `GlassGroup.swift` | `pressPlacedGlassMembers` and `springGlassPlacement`: which members a press moves, which of their layers spring, and the spring itself are in `LoomGlassMemberPress` |
| #1280 | `ChartPreviewLayer.swift` | `updateChromeStyle`: corner radius and tint of the glass and classic styles are in `LoomChartPreviewChromePlan` |
| #1282 | `Theme.swift` | `identity`, `samePalette` and `sameFonts`: how a theme is hashed and compared is in `LoomThemeIdentity` and `LoomThemePalette` |

**Apple import removed:** `LoomUI/ModalContext.swift` no longer imports AppKit. The parts that need views and windows moved to files that already imported it: `LoomModalOverlayPresentation` (unchanged), the current source view and the beep to `Modal.swift`, and the interaction anchors to `Interaction.swift`. Callers that pass an `NSView` compile as before.

**Checks**

- M1, macOS 27, Xcode 27.3: LoomUI, LoomTools, loombench and the test targets build. LoomUIPortableTests (2293) and LoomNavigationTests (38) pass.
- M1, 17 LoomUITests classes for themes, modals, charts, glass and interaction: 197 tests, 195 passed, 1 skipped itself and 1 failed. The failure is `GlassWaveTests.testTheDiscMatchesTheReferenceShaderInEveryMode` (a difference of 3 where 2 is allowed). It failed with the same lines on 63efc19c, before this change, and this PR doesn't touch the shader.
- Linux: LoomDesktop (1133), the shared suites (5104) and the other nine suites (532) pass; 2 tests skipped themselves.
- New tests cover the glass press rules and spring, the preview style, a source of any object type, and theme identity: that it doesn't depend on order, that every input changes it, and how two themes are compared.

**Not checked:** modal and menu tests that put a window on screen (13 in these classes), the other LoomUITests classes, and GPUs newer than the M1.
