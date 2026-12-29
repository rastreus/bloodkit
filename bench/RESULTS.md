# Blood against a Swift reference

The same demo, twice: BloodKit's aurora, 20,000 particles and HUD in Blood, and a plain
Swift 6.4.4 port in [swift-reference/](swift-reference). Both use the same Metal source, passes
and workload. [compare.py](compare.py) builds and runs the two and explains how it takes each
figure.

```sh
uv run bench/compare.py                    # the working tree
uv run bench/compare.py --blood e7c304b    # the Blood demo before this work
```

All results are from December 28, 2026, on an Apple M3 Max with macOS 27.3, Blood 0.0.25 and
Apple Swift 6.4.4. They are medians of 9 runs and 7 clean builds, in alternation.

## Before and after

| Median | Blood before (`e7c304b`) | Blood after | Swift |
| --- | ---: | ---: | ---: |
| CPU per frame | 0.093 ms | 0.093 ms | 0.116 ms |
| GPU per frame | 1.294 ms | 1.293 ms | 1.292 ms |
| Binary | 285,888 bytes | 252,112 bytes | 166,160 bytes |
| Its sections, unpadded | 228,504 bytes | 200,704 bytes | 122,105 bytes |
| Source tokens | 17,694 | 14,801 | 8,298 |
| Same, with comments | 19,681 | 16,357 | 9,339 |
| Clean build | 1.07 s | 1.11 s | 1.69 s |

"Before" is its own run against the same Swift, which then took 0.118 ms of CPU and 1.68 s to
build. CPU moves by about 0.005 ms from run to run, so Blood's did not change. The clean build
got 0.04 s slower.

## What changed

Each step was measured alone. Binary and section sizes are exact.

| Step | Binary | Sections | Tokens |
| --- | ---: | ---: | ---: |
| Baseline | 285,888 | 228,504 | 17,694 |
| Build with `--opt 1 --lto thin` | 252,112 | 207,982 | 17,694 |
| Move the `Picture` benchmark to its own program | 252,112 | 200,888 | 16,364 |
| Drop Metal calls that set a default | 252,112 | 200,704 | 16,214 |
| Keep `Insets` with the renderer | 252,112 | 200,704 | 14,801 |

- **Most of the token drop is scope.** Tokens cover the files the demo does not build without.
  Two steps let it build without `kit/picture.blood` and `kit/game.blood`, which it never drew
  with. That code is still in the repository. Only about 150 tokens were deleted outright.
- The deleted code is four native declarations, their four allowed symbols and their calls. The
  Metal headers document `DontCare` as the default load action and `One` as both source blend factors.
- The last of the profiler's 660 frames, with the same seed and a fixed CPU reading, is
  identical in every one of its 3,168,000 pixels before and after.

## Tried and left out

| Idea | Result |
| --- | --- |
| `--opt s` or `--opt z` with full LTO | 204 KB or 188 KB, but 0.113 ms of CPU. The particle loop is no longer vectorized. |
| `--lto full` | The size of `--opt 1 --lto thin`, but clean builds take 1.6 s |
| `--opt 1` alone | 254 KB, but 0.133 ms of CPU |
| Wildcards in the allowed symbols | Fewer tokens, but `set*` would allow calls nobody reviewed |
| Moving the UIKit symbols out of `package.blood` | About 300 tokens, but `AGENTS.md` wants one manifest for every native symbol |

There was no dead native surface to remove. Every declaration and allowed symbol has a user.

## Where Swift leads

- **Source.** Blood needs 1.8 times the tokens. Its native declarations (2,734) and allowed symbols
  (1,002) are a quarter of its source and 57% of the gap. Swift imports the same things from the SDK.
  Much of the rest is explicit `release` calls and a kit that also serves other programs.
- **Binary.** Blood's is 1.5 times the size. About 135 KB of its code is Blood's own runtime and standard
  library, and about 32 KB is BloodKit. Swift's runtime ships with macOS.

## Where Blood leads

- **CPU.** All of the gap is the particle step, about 61 µs against 78 µs. LLVM vectorizes Blood's loop
  and not Swift's. Five other ways to write the Swift loop, with separate fields or unsafe buffers among
  them, came out the same. Explicit SIMD would probably change that, in either language.
- **Clean build.** This is against `swiftc -O` with whole-module optimization. `-Onone` takes 0.73 s.

## Checks

All 29 tests, check and lint pass. The demo, five examples and `picture` report zero GPU errors
offscreen. New iPhone 17 and iPad Pro 11-inch (M5) simulators pass `ios/measure.sh`: 60 fps on the iPad, and
59.7 (Arena) and 54.9 fps (Racing) on the iPhone.

The visible frame rate is confirmed for the baseline (59.7 fps) and the Swift port (59.7 fps), but
**not for the final Blood build**. The Mac's screen was locked by then, and every Blood
build, the baseline included, draws no frames behind the lock screen.

## Against the original post

A post on X on December 28, 2026 made this comparison on an M4 Max with a different Swift port.

| | Blood | Swift |
| --- | ---: | ---: |
| CPU per frame | 0.080 ms | 0.083 ms |
| GPU per frame | 1.446 ms | 1.445 ms |
| Binary | 269 KB | 177 KB |
| Source tokens | 14,433 | 7,262 |
| Clean build | 1.02 s | 0.74 s |

GPU parity, the binary gap and a source ratio near two all reproduce. CPU parity and Swift's faster build do
not. That port and its build flags are not at hand, so the reason is unknown. The post does not say
how it counted tokens, so compare its ratios and not its totals.
