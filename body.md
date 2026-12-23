Part of #1280.

LoomDesktop drew `FireTimer` as a plain full ring that never moved. It now counts down like on macOS, from the same timing code. This is the second half of my claim there, after #1919.

**Moved from LoomUI to LoomCore**

- `FireTimerTiming.swift` with its tests: geometry, pause handling, repaint pace and event times.
- The rules that lived inside LoomUI's `FireTimer.swift`: the timer state with its `half` and `timeout` events, the color blend, and the numbers of the spark emitter. They are now `FireTimerState`, `FireTimerBlend` and `FireTimerEmitter`, and LoomUI uses them instead of its own code. Its Core Animation drawing stays.

**What LoomDesktop gains**, following `specialised.md`:

- The ring empties over the remaining time and holds at 99 % at the start. The `disc:` behind it, the `colors:` blend and `lineWidth:` work.
- Sparks fly off the head of the ring. With `sparksWhilePaused: true` they keep coming while paused, using the same simulation as macOS.
- `paused:` holds the ring, and `.onChange` gets `"half"` and `"timeout"` once each.

Two differences from macOS remain in the default sparks: a timer opened midway shows them at once instead of building up, and they disappear when the ring empties instead of fading out.

**One fix on macOS:** when both events were due together and the `half` handler restarted the timer, the restarted timer never sent its own `timeout`. Now it does.

**Apple imports removed:** `import Darwin` is gone from `Sources/LoomBenchSupport/Counters.swift` and `DarwinCounters.swift`, which now need only Foundation. Both files stay macOS-only; they only lose the import.

![Before and after](https://raw.githubusercontent.com/Asofwar/Loom/assets/fire-timer/fire-timer.png)

**Tested**

- Linux, Swift 6.2.3, on the current commit: the package and LoomDesktop build. All 5 LoomDesktop timer tests and all 16 shared timer tests pass, including new ones for timeouts of 1e30 and larger, infinity and NaN. The whole LoomDesktop suite (636 tests) passed on the previous commit.
- Linux, all of LoomTests and LoomUIPortableTests, on an earlier version (on top of 8f0dd52e): no failures.
- macOS 27.2 on Apple silicon, Swift 6.4.2 (Command Line Tools), on the current commit: `swift build --build-system native` builds LoomBenchSupport, LoomUI, LoomTools and loombench in Debug. The 16 shared timer tests pass there with a small stand-in for XCTest. No existing test covers `FireTimerLayer`, so a small program ran it before and after this change: remaining time, colors, ring drawing, spark settings and events are the same, except for the fix above.
- The screenshots are from LoomDesktop on Linux, taken before the last changes.

**Not tested:** the macOS test suites with the real XCTest (no Xcode on that Mac), a build with Xcode 26.2, and LoomDesktop on Windows.
