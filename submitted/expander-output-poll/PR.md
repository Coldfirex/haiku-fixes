# Expander: wait for output with poll(), let the window set the pace

Follow-up to #1195, where @phoudoin suggested waiting on the command's pipes with `poll()` instead of sleeping, as TextSearch's Grepper does with `select()`.

When `ExpanderThread` found nothing to read on the command's pipes, it slept 100 ms. That sleep did two things:
- It delayed output that arrived during the sleep.
- It paced long listings. While the thread slept, the pipe filled up, so the command had to wait.

Replacing the sleep with `poll()` alone made "Show contents" worse. The thread read a 20,000-line `unzip -l` listing as fast as unzip wrote it. Its messages piled up in the window's queue faster than the window could insert the lines, and the window took up to 1 s (x86_64) or 2.8 s (VM, gcc2) to answer until it caught up (table below).

This change:
- **Waits on both pipes with `poll()`.** Output is read as soon as it arrives.
  - The 100 ms timeout stays, so `GenericThread` still sees a quit request.
  - A closed error pipe is left out of the set, so that it cannot make `poll()` return at once over and over.
  - As before, the thread only waits when it read nothing. More error lines can be in the stream's buffer, where `poll()` does not see them.
- **Sends each batch of output lines with a reply.** The thread waits until the window has taken the batch, so the window sets the pace. The wait is limited to 1 s, for a window that is showing an alert or waiting for the command to stop.

## Other systems

- Upstream Haiku (master) and air/OS still sleep 100 ms.
- R5OS has no change to this file.

## Revert plan

Revert this commit. No other change depends on it. Expander then sleeps 100 ms again, as after #1195.

## How this was tested

`main` (df460eb581) and this branch were built from the same tree, outside jam with the flags in the Jamfile:
- **Laptop:** i7-7700HQ, x86_64, RenkuOS nightly hrev60072+2732 (built 2026-12-13).
- **VM 109:** x86_gcc2 hybrid, same nightly, gcc2 and gcc 15 (x86) builds.

Both compilers build it without warnings in `ExpanderThread.cpp`.

**"Show contents" of a zip of 20,000 files**, 5 runs each. "Window caught up" is the time from "Show contents" until the window answers a scripting request (`hey Expander get Title of Window 0`) in under 100 ms after unzip has exited. "Slowest answer" is the slowest such request while the listing runs, sent every 0.1 s.

| Laptop (x86_64) | Window caught up | Slowest answer |
|---|---|---|
| main | 1.22–1.41 s | 92–108 ms |
| `poll()` only | 1.51–1.98 s | 832–967 ms |
| this branch | 0.86–1.02 s | 27–28 ms |

| VM 109 (gcc2) | Window caught up | Slowest answer |
|---|---|---|
| main | 2.27–2.45 s | 658–790 ms |
| `poll()` only | 2.15–3.52 s | 1.60–2.80 s |
| this branch | 2.75–2.98 s | 30–36 ms |

On VM 109 the x86 (gcc 15) build, 1 run each, gave the same picture: main caught up after 2.48 s, with a slowest answer of 783 ms; this branch after 3.05 s, with 42 ms.

The window now answers within about 40 ms throughout the listing, on both machines. On VM 109 the whole listing takes about 0.4 s longer than on `main`, because the thread waits for the window. On the laptop it is faster.
**Expanding the same zip** (2 runs each, including a 2 s start):

| | main | this branch |
|---|---|---|
| Laptop | 13.5 s, 12.9 s | 13.5 s, 13.3 s |
| VM 109 (gcc2) | 23.8 s, 22.7 s | 23.2 s, 23.2 s |

All 20,000 files arrived every time. Expanding is dominated by the disk, so it takes as long as before.

**Behaviour checks, on both machines and both builds:**
- A password-protected zip shows the password prompt.
- Hide contents 1 s into the listing: unzip is gone within 13 ms, and the window answers within 25 ms. The hide request itself took 24–28 ms with this branch, against 93–100 ms (laptop) and 753 ms (VM 109) on `main`.
- Stop during an expand, with the confirmation alert left open for 3 s, then Continue: the expansion finishes with all 20,000 files.

Assisted-by: Claude Opus 5.5
