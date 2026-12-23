Part of #1747 (Cut LoomDesktop's CPU work per frame in chats, search and media grids)
Part of #540 (Arena: chat-stream-burst)

## Key change

LoomDesktop splits a text into glyph clusters with fewer copies. The lines, their widths and the pictures stay the same.

- **A cluster keeps the number of its style instead of the style.** The styles are stored once for each text. Copying a line's clusters no longer retains and releases a font and a color for every letter.
- **A run is shaped with its own string.** Before, every run of a text with several styles was cut out of the whole text through `NSString`, which turned it into UTF-16 and back.
- **The run is looked up once, not for every cluster.** The loop copied the run's range and style for each letter.
- **Common letters skip the Unicode property tables.** Latin, Cyrillic, Hebrew, Arabic, kana, common ideographs and Hangul letters are recognized by their range. Everything else takes the same path as before.

All of it is in `ClusterLine.swift`.

## Reason

In a profile of `chat-stream-burst`, `LoomClusterText.breaker()` took about 16% of LoomDesktop's main thread: while an answer is streamed, its text is split again for every new piece.

## Screenshot/video result (before/after)

The pictures don't change. I compared the final scene of eight benches with their full data at window size, two pictures from each build:

- `chat-rich-text`, `chat-fling-live`, `sidebar-drag-reflow`: identical in every pixel.
- `search-typing`: old and new are identical. Only a 6x39 strip at the right edge changes between two runs of the same build.
- `chat-stream-burst`, `chatlist-live`: only the moving "typing" dots differ, as they do between two runs of the old build.
- `chat-emoji-wall`, `window-resize`: only playing emoji and one playing sticker differ, because they are in another phase.

No text differs anywhere, including bold, code, links, strikethrough, highlights, Cyrillic and Arabic. `--shot` pictures of 40 screens are identical too.

`chat-stream-burst` with `--bench`, 240 frames, in an X11 session (Xvfb) on Linux x64 with software Vulkan. Two Release builds made the same way, main 83f9a2a and the same commit with this change, run in turns, 8 runs each. Medians, with the lowest and highest run in brackets:

| ms per frame | Before | After | Change |
| --- | ---: | ---: | ---: |
| `frameMs`, mean | 1.141 (1.131–1.316) | 0.941 (0.923–0.958) | **−17.5%** |
| `frameMs`, p95 | 3.119 (3.037–3.709) | 2.380 (2.316–2.421) | **−23.7%** |
| CPU time of the whole process | 8.912 (8.386–13.933) | 8.892 (8.204–9.545) | −0.2%, within noise |

`frameMs` is the time LoomDesktop needs to lay out and paint a frame. The slowest new run is faster than the fastest old one, for the mean and for p95. The process time also contains software rasterizing and varies by more than the 0.2 ms saved here, so it shows no difference. Peak memory is the same (302 MB).

Three other scenes with a lot of text, 4 runs of each build in turns: `frameMs` changes by −2.1% in `search-typing`, −2.6% in `chat-rich-text` and −2.4% in `window-resize`. Those ranges overlap, so I don't claim a gain there, but nothing got slower and memory didn't grow.

The branch was rebased since, without conflicts. Main got #2381 in the meantime, which makes another part of the same scene cheaper, so the share of this change on current main will differ. I haven't measured it there.

## Testing

On Linux, no failures except one that main has too:

| Commit | Suite | Tests |
| --- | --- | ---: |
| 20c5b33a (this branch, on main 6d77137) | LoomDesktop | 1262 |
| 20c5b33a | `ParagraphTests`, `TextFlowTests` | 29 |
| 34fce0c4 (same change on main 83f9a2a) | LoomTests | 3003 |
| 34fce0c4 | LoomUIPortableTests | 2650 |

The one failure is `HostedPlaybackRulesTests.testTheRangeEndsWhereALayerWouldChangeItsVisibility` in LoomUIPortableTests. It fails the same way on 83f9a2a without this change.

Three new tests in `ParagraphTests`:

- A text with plain, struck, bold and attachment runs is shaped run by run with the right strings, and every glyph keeps its style, gap and advance.
- An ellipsis keeps its own color for all three truncations, also when a line is cut twice.
- Every 16-bit character gets the same direction and whitespace answer as its Unicode properties give, so the letter ranges can't be wrong.

Limits:

- Measured on Linux with software Vulkan, not on the reference machine.
- The timings and pictures are from 34fce0c4, the same change before the rebase.
- The machine for the pictures had no Chinese or color emoji fonts, so those letters were empty boxes in both builds. Their direction and whitespace are covered by a test, not by pictures.
- `ClusterLine.swift` is portable code that macOS compiles too. macOS and Windows weren't built or measured.

## Confirmation

- [x] I confirm that I have tested the affected behavior and verified that it works properly, or verified the content and links for a documentation-only change.
