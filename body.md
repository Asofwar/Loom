Part of TelegramMessenger/telegram-macos#1542.

Three separate commits.

**`Counter.swift` no longer imports AppKit.** The file no longer uses any Core Animation type itself: it imports only Foundation and LoomCore. The glyph layer with its roll and fade animations is now `LoomCounterGlyph` in `Sources/LoomCoreAnimationCA/Layers.swift`, which already imported QuartzCore, so no import is added anywhere. Counters on macOS behave as before.

**LoomDesktop draws `secretText`.** Until now it ignored the modifier and drew the document's own string. The host sets the text with `Screen.setSecretText(_:for:)`, and `nil` removes it, as with `LoomView` on macOS.

- `format` works as on macOS: the first `%@` is replaced, and without a host text the `Text` is empty.
- The text stays out of the text block cache and the shaping cache on the Swift side, the digits of a rolling `counter()` included, and its text block is freed once the text is removed.
- It isn't in the state or the encoded document, and the copy menu doesn't offer it.
- One difference from macOS: the accessibility tree never contains the text. On macOS VoiceOver can read it. LoomDesktop doesn't know whether a screen reader is running, so it stays silent.

**Formatting a date in some time zones crashed on Linux.** Foundation lists 442 zone names, and 11 of them are old names such as `Asia/Calcutta` and `America/Godthab`. Ubuntu 24.04 has no files for those in `/usr/share/zoneinfo`: `TimeZone` accepts the name, but `DateFormatter` then crashes. For a zone without a file, Loom now uses its offset at that date, as it already does on Windows. The file check runs once per zone name while the name stays cached. This also fixes the crash of `FormatBuiltinTests.testEveryKnownZoneFormatsItsOwnClock`; the test is unchanged and also passes with `/usr/share/zoneinfo` missing.

**Tested**

- Linux, Swift 6.2.3, on the current commit (on top of 8cebfc2c): all 788 LoomDesktop tests pass, 6 of them new, and so do `FormatBuiltinTests` and the shared counter tests. All of LoomTests and LoomUIPortableTests passed on the same changes a few commits earlier (on top of 1ec0f739).
- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools), on the current commit: LoomUI and LoomTools build with `--build-system native`, and `CounterTests` and `RollTests` pass. `PieChartTests` and `TextBaselineTests` passed on the earlier base. That Mac has no Xcode, so the tests ran through a small stand-in for XCTest.

**Not tested:** the other macOS test suites, a build with Xcode 26.2, and LoomDesktop on Windows.
