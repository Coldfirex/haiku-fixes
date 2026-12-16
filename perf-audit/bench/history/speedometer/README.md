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
