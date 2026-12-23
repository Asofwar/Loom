Closes #1504

LoomDesktop now plays `.sound`, `.audio` and `audio.*` on Linux and Windows. Before this, documents with sound ran silently there. It is separate from the system sounds of #1668, which play single files through `Platform.current.sounds`.

### What changed

- **LoomAudio builds without Apple frameworks.** Sessions, voices, music, limits and the plugin are shared. `AVAudioEngine` sits behind three small protocols in `AudioPlayback.swift`; its code moved to `AudioNodes.swift`, and the macOS build still uses it.
- **A mixer in plain Swift** (`AudioMixer.swift`): 48 kHz stereo, resampling, pan, distance, crossfades and seamless loops.
- **Sound output in LoomDesktop** through `cpal`, on the default device. If a playing device goes away it is opened again at once. If it does not play, the next tries wait 1, 2, 4 and then 8 seconds. Without a device the screen runs silently.
- **One Apple import fewer.** `AudioEngine.swift` and `AudioStream.swift` both imported AVFoundation; now only `AudioNodes.swift` does.
- **LoomDesktop builds on Linux next to PlatformServices again** (second commit). Since #1666 `WindowsTray.swift` imports `PlatformWindows`, but the package added that dependency only on Windows. The tray tests use a fake owner and now run on Linux too.

LoomDesktop now needs the ALSA library on Linux. The workflow and the READMEs list it.

This is built on the portable clips, placement and settings from #1711.

### How it was tested

**Linux.** The 10 new mixer tests, 6 output tests and 5 LoomDesktop tests pass. The whole LoomDesktop suite runs 510 tests with one failure, `PortalSmokeTests`, which reports its own skip as a failure.

I also ran LoomDesktop against a PulseAudio null sink and recorded it. A loop started and stopped on click, a sound panned left was silent on the right, and a playing loop came back after the sink was removed and added again. With an earlier version of this branch, music looped for 32 seconds and every 8-second pass had the same levels. With no sound device the process stays alive and uses about 3% CPU.

**macOS.** `LoomAudio` compiles in debug and release without warnings (Swift 6.4.2, macOS 27.2, Apple silicon), on main at 3939f7e; the audio sources have not changed since. `loomaudiobench` in release, 40,000 steps, was run once before and once after on an earlier version of this branch: median render times differ by at most 0.2 µs per 256 frames and memory blocks do not grow. Median `update()` was 0.3 to 3.8% higher and p95 render with 32 voices 5 to 6% higher; other code in the same run varied by more, so I can't tell that from noise. XCTest is not available on that Mac, so `LoomAudioTests`, whose helpers I adapted to the split, has not been run.

**Windows.** Not run. `cargo check` passes for `x86_64-pc-windows-msvc`; the Swift part was not built there.

### Not included

- Only built-in sounds; LoomDesktop has no source for package sounds yet.
- `spatial: .hrtf` uses the same panning as `.panning` in the new mixer.
- LoomDesktop on macOS still has no sound.
