# Blood against a Swift reference

The same demo, twice: BloodKit's aurora, 20,000 particles and HUD in Blood, and a plain
Swift 6.4.4 port in [swift-reference/](swift-reference). [compare.py](compare.py) builds and
runs both and explains how each figure is taken.

## Baseline

Blood at `e7c304b`, before any change. Apple M3 Max, macOS 27.3, Blood 0.0.25,
Apple Swift 6.4.4. Medians of 9 runs and 7 builds, in alternation.

| Median | Blood | Swift |
| --- | ---: | ---: |
| CPU per frame | 0.094 ms | 0.115 ms |
| GPU per frame | 1.280 ms | 1.281 ms |
| Binary | 285,888 bytes | 166,144 bytes |
| Source tokens | 17,694 | 8,278 |
| Same, with comments | 19,681 | 9,319 |
| Clean build | 1.07 s | 1.66 s |
