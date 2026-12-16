# Speedometer 3.1 in WebPositive

Source: WebKit/Speedometer, branch release/3.1, commit 1386415be8fe, unpacked as
`~/spd/sp` and served on the machine itself by `spserve.py`, so the network plays no part.
Run: `spdrun.sh <passes> <iterations>` from `~/spd`. Higher is better.

The script starts a fresh browser with empty settings for every pass (the user's settings
are moved aside and put back), sets the window to 1221x658 and records where it stops
if the browser freezes.

## Trial on VM 108, 2026-12-16 (proof that it runs, not a benchmark result)

Nightly hrev60072+2732, kernel d4292f36, haikuwebkit 1.10.0-2, x86_64, 10 iterations each:

| Pass | Score | Note |
|---|---|---|
| 1 | 3.288 +- 0.120 | window 901x598 in the start log, screen saver on |
| 2 | 3.439 +- 0.325 | window 1221x658, two slow iterations (2.65, 2.67) |
| 3 | 3.533 +- 0.119 | window 1221x658 |

One earlier complete run scored 3.572 +- 0.170 (window 901x598).
VM 109 was building or running a disk stress test on the same host meanwhile.

- The passes differ by about 7%, so one pass can't show a small change.
- The first full run ever froze after about 2 minutes in Perf-Dashboard. WebPositive had
  restored old tabs, one with a second copy of the test. No stacks; cause not known. Not seen
  in the four complete runs since.
- Every iteration logs one script error from Perf-Dashboard ("{} is not iterable"). Not looked into.
- The screen saver must be off; keep the display awake.

Next: the laptop, all builds with the same haikuwebkit package.

## Laptop series, 2026-12-16 (incomplete)
x86_64, internal NVMe, haikuwebkit 1.10.0-2, window 1221x615, 10 iterations per pass, pass 1 not counted. One series per build, in the order
stock, 2914open, 2914, 2848, 2732, 2619, 2419. "stock" = official nightly 2732; the others are our own builds of the same sources and compiler.

| build | passes | median | range |
|---|---|---|---|
| 2419 | 4 | 3.337 | 3.304 to 3.389 |
| 2619 | 5 | 4.892 | 4.776 to 4.992 |
| 2732 | 5 | 4.943 | 4.837 to 5.023 |
| 2848 | 5 | 4.954 | 4.832 to 4.975 |
| 2914 | 5 | 4.878 | 4.830 to 4.976 |
| 2914open | 5 | 5.029 | 4.962 to 5.091 |
| stock | 5 | 4.707 | 4.672 to 4.742 |

- 2732 against stock: the same source revision, 5% apart. So compare our builds only with each other.
- 2619 against 2419: +47%. Which change did it is not known yet.
- 2619 to 2914: all within each other's ranges.
- 2914open (2914 + the fixes open then) against 2914: +3%, ranges overlap slightly. Needs alternating runs.
- 2419: only four passes; the laptop's NVMe drive stopped answering in pass 6 (no fault of the benchmark). To be repeated; 2419/ has no pass files.
- Missing: 2109, 1826, 1434, the closing stock run, 2979. On hold until the user decides about the drive.
