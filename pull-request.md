Part of #539 (Arena: chat-selection)
Part of #503 (chat-selection)

The same change also saves instructions in #535 (Arena: chat-fling-live).

## Key change

Every bubble of a chat casts a shadow from a path. On macOS the GPUI renderer measured that path and searched it for the straight middle it can cut out in every frame, although neither the path nor its scale changes while the bubble moves.

`Cache::outline` now keeps both results as long as the shadow is drawn. The key is the path's commands, its style, the transform and the reach of the blur. An entry that wasn't drawn in a frame is dropped at the end of it, and there are never more than 1024. Shadows that are blurred at a reduced scale, and shadows of more than one shape, are measured in every frame as before.

What is drawn doesn't change.

## Reason

In Callgrind the search alone takes about 30,000 instructions for a bubble outline of 11 commands and 61,000 for one of 19, for each bubble in each frame. In `chat-selection` all visible bubbles move at once.

## Screenshot/video result (before/after)

The pictures stay the same: all 32 pictures of `chat-selection`, `chat-fling-live`, `chat-stream-burst` and `chat-rich-text` (four moments each, day and night) are identical byte for byte before and after.

`LoomLayoutBench --backend gpui` on an M1, 10 runs per side in turns, both Release builds made from main 83f9a2af, without and with this change. Medians per frame; the spread is the range between runs of the same build:

| Bench | Track | Before | After | Change | Spread |
| --- | --- | ---: | ---: | ---: | ---: |
| chat-selection | instructions, million | 8.654 | 8.255 | **−4.6%** | 2.5% |
| chat-fling-live | instructions, million | 14.319 | 13.955 | **−2.5%** | 1.2% |
| chat-selection | frame, ms | 3.488 | 3.481 | −0.2% | 20.5% |
| chat-fling-live | frame, ms | 3.928 | 3.923 | −0.1% | 7.7% |
| chat-selection | frame p95, ms | 8.381 | 8.349 | −0.4% | 27.7% |
| chat-fling-live | frame p95, ms | 8.136 | 8.241 | +1.3% | 4.5% |
| chat-selection | GPU, ms | 2.362 | 2.373 | +0.5% | 1.5% |
| chat-fling-live | GPU, ms | 2.708 | 2.692 | −0.6% | 1.7% |
| chat-selection | energy, mJ | 0.806 | 0.778 | −3.5% | 29.1% |
| chat-fling-live | energy, mJ | 1.711 | 1.675 | −2.0% | 17.5% |
| chat-selection | peak memory, MB | 171.0 | 171.5 | +0.3% | 3.6% |
| chat-fling-live | peak memory, MB | 241.8 | 242.0 | +0.1% | 6.7% |

Only the instructions change by more than the spread. These are my numbers, not the reference machine's; the record of `chat-selection` there is 9.172 million.

## Tests

The renderer's tests (`cargo test`, module `v2`) pass on the M1: 88 passed, 8 are ignored on main too. New: `an_outline_is_found_once_while_it_is_drawn`, which checks that a changed path, style, scale or blur is measured again and that an entry goes once its shadow is no longer drawn.

Limits:

- Measured and tested on main 83f9a2af. The branch was rebased to 65c5722e since, without conflicts. The test run had one more commit on top, which I left out because it saved nothing.
- With `--unpaced` the saving is within noise (`chat-selection` −2.3% with a spread of 5.3%), probably because not every frame is drawn there.
- `chat-albums-loading` and `everything-window` couldn't be compared. They crash on this M1 on main as well (a stack overflow in `GPUIMirror`).
- The other scenes were only measured together with the commit I left out: 33 scenes, `--unpaced`, two runs per side. The largest rise beyond the spread was +0.5% (`chat-glass-chrome`), the largest fall −1.3% (`chat-rich-text`).

## Confirmation

- [x] I confirm that I have tested the affected behavior and verified that it works properly, or verified the content and links for a documentation-only change.
