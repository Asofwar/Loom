Part of TelegramMessenger/telegram-macos#1542.

Two separate commits.

**`Counter.swift` no longer imports AppKit.** The file no longer uses any Core Animation type itself: it imports only Foundation and LoomCore. The glyph layer with its roll and fade animations is now `LoomCounterGlyph` in `Sources/LoomCoreAnimationCA/Layers.swift`, which already imported QuartzCore, so no import is added anywhere. Counters on macOS behave as before.

**Formatting a date in some time zones crashed on Linux.** Foundation lists 442 zone names, and 11 of them are old names such as `Asia/Calcutta` and `America/Godthab`. Ubuntu 24.04 has no files for those in `/usr/share/zoneinfo`: `TimeZone` accepts the name, but `DateFormatter` then crashes. For a zone without a file, Loom now uses its offset at that date, as it already does on Windows. The file check runs once per zone name while the name stays cached. This also fixes the crash of `FormatBuiltinTests.testEveryKnownZoneFormatsItsOwnClock`; the test is unchanged and also passes with `/usr/share/zoneinfo` missing.

**Tested**

- Linux, Swift 6.2.3, on the current commit (on top of bdb13fa5): all 783 LoomDesktop tests pass, and so do all of LoomTests and LoomUIPortableTests.
- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools), on the current commit: LoomUI and LoomTools build with `--build-system native`, and `CounterTests` and `RollTests` pass. That Mac has no Xcode, so they ran through a small stand-in for XCTest.

**Not tested:** the other macOS test suites, a build with Xcode 26.2, and LoomDesktop on Windows.
