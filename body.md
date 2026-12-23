Part of #543 (Arena: chatlist-hover-sweep)
Part of #544 (Arena: chatlist-live)

The same change also speeds up #535, #559 and #561 on Linux.

## Key change

LoomDesktop walks the element tree twice per frame: once to paint and once to find the element under the pointer, which sets the cursor. Both walks are cheaper now.

- **No closures in the walk.** `Painter.shownChildren` returns a plain iterator instead of calling a closure per child. Much of the walk's time was reference counting around those closures.
- **Childless elements end the hit test early.** They only compare the point with their own frame.
- **No search for `zIndex` where the document has none.** Otherwise `Element.raisesChildren` looks for raised children inside LoomCore.
- **`children`, `frame`, `styleStamp` and `renderObject` of `Element` have inlinable getters.**
- **The cursor is checked every 50 ms during motion while the pointer rests** (`CursorChecks`). A frame that isn't followed by another within 1/30 s always checks, and so does every pointer move, so the cursor is right once things stop. This is the second commit on its own, so it can be dropped without touching the rest.

The only intended change in behavior is the last one: while something moves under a resting pointer, the cursor can be up to 50 ms late.

## Reason

In a profile of `chatlist-hover-sweep`, `chatlist-live` and six other scenes, the hit test for the cursor alone took 9 to 23% of the samples on LoomDesktop's threads.

## Screenshot/video result (before/after)

The pictures stay the same: of 32 LoomDesktop scenes (5 demo, 27 bench) in light and dark, 31 are identical byte for byte before and after. `chat-stream-burst` is left out because it sometimes draws differently on main too. Six bench scenes draw an empty screen in `--shot` without data, `chatlist-hover-sweep` and `stories-collapse` among them, so they weren't compared.

Process CPU time per frame, as `--bench` reports it. Linux x64, X11 (Xvfb), software Vulkan, 4 cores, both Release builds made the same way from main 633ae730, without and with this change, and run in turns. Medians, with the lowest and highest run in brackets:

| Bench | Runs each | CPU ms before | CPU ms after | Change | p95 frame before | p95 frame after |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| chatlist-live | 8 | 8.20 (7.80–8.65) | 7.11 (6.60–7.62) | −13.2% | 5.65 | 4.37 |
| sticker-grid-fling | 4 | 5.18 (4.97–5.33) | 4.66 (4.49–4.87) | −10.0% | 4.42 | 3.27 |
| search-typing | 4 | 8.10 (7.51–8.25) | 7.36 (6.96–7.84) | −9.1% | 13.87 | 13.98 |
| chat-fling-live | 2 | 11.89 (11.67–12.11) | 11.08 (10.76–11.40) | −6.8% | 3.41 | 2.55 |
| stories-collapse | 2 | 10.99 (10.97–11.00) | 10.40 (10.36–10.43) | −5.4% | 3.94 | 3.19 |
| modal-over-list | 2 | 14.72 (14.66–14.77) | 14.01 (13.82–14.21) | −4.8% | 4.61 | 3.68 |
| chatlist-hover-sweep | 8 | 14.25 (13.64–15.46) | 13.64 (12.90–14.18) | −4.3% | 6.38 | 4.93 |
| media-grid-fling | 2 | 38.80 (38.60–39.00) | 37.94 (36.10–39.78) | −2.2%, within noise | 5.27 | 3.50 |
| profile-parallax | 6 | 25.82 (23.52–28.81) | 25.54 (24.91–28.61) | −1.1%, within noise | 24.37 | 24.45 |

In `chatlist-hover-sweep` and `search-typing` the two ranges overlap, so those gains are less certain than the others above the noise.

All of these numbers are for both commits together. I'm still measuring the first commit alone and will add that here.

Median peak memory moves by −4 to +2 MB depending on the scene, with no direction. These are my numbers on software rendering, not the reference machine's.

Tests on Linux, no failures:

| Commit | Suite | Tests |
| --- | --- | ---: |
| 3605cd16 (this branch, on main 1dec2aa5) | LoomDesktop | 1163 |
| 0c1d15ab (same change on main 2ec4a385) | LoomDesktop | 1136 |
| 0c1d15ab | shared package | 5097 |

New tests: `CursorChecksTests`, `PaintOrderTests` and one in `PaintTests` for clicks on childless elements.

Limits:

- Timings and pictures come from 765ad0d5, this change on main 633ae730, compared with 633ae730 itself. The branch was rebased since; the one later adjustment is `changesContent`, a new caller on main that now uses the iterator.
- Pictures can't show the less frequent cursor check. Only `CursorChecksTests` covers it.
- `Runtime.swift` and `PaintOrder.swift` are shared with macOS and weren't compiled there yet. Windows and Wayland weren't measured or tested.

## Confirmation

- [x] I confirm that I have tested the affected behavior and verified that it works properly, or verified the content and links for a documentation-only change.
