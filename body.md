Part of #1281.

LoomDesktop had its own layout and rules for `SearchField`, and they differed from macOS. It now uses `LoomSearchFieldModel`, `LoomSearchFieldLayout`, `LoomSearchFieldText` and `LoomSearchFieldReplacement` from LoomCore, and its own copies are deleted. The magnifier and clear button shapes move from LoomUI's `SearchField.swift` into LoomCore as `LoomSearchFieldIcon`, and both platforms draw from them.

**What changes in LoomDesktop**, each as on macOS:

- An idle, empty field centers the magnifier and placeholder. They slide to the left edge in 0.2 s when the field gets focus, or move at once when motion is reduced.
- `.loading(true)` shows a spinner in place of the clear button while the field has focus. Clicking it clears the query, or ends an empty search.
- `chrome: false` draws only the text, caret and selection, as `controls.md` says. Before, the fill, magnifier and placeholder were still there. Leading padding now insets the text.
- The magnifier takes the field's `tint`, and both icons otherwise use `grayIcon`.
- Text starts 8 points further right, where the shared layout puts it.

Right-to-left mirroring is kept. On macOS nothing should change: LoomUI draws the same icons from the shared shapes.

![Before and after](https://raw.githubusercontent.com/Asofwar/Loom/assets/search-field/search-field.png)

**Tested**

- Linux, Swift 6.2.3, on the current commit (on top of 3939f7e1): the package and LoomDesktop build. All 437 LoomDesktop tests and all 16 shared search field tests pass; 11 of them are new.
- Linux, all of LoomTests and LoomUIPortableTests, before the last rebases (on top of 14e27a2e): everything passed except 2 `LayoutWorkCountTests`. They failed the same way on main without this branch, and pass on the current commit.
- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools), before the last rebases: `swift build --build-system native` builds LoomUI and LoomTools. The old and new icon drawing code, copied into a small program, gives identical bytes in 20 cases (both icons, two colors, five scales).
- The screenshots above are from LoomDesktop on Linux. It was linked with a gpui library built from an earlier main, with the newer host functions it lacks stubbed.

**Not tested:** the test suites on macOS (no Xcode on that Mac), a build with Xcode 26.2, and LoomDesktop on Windows.
