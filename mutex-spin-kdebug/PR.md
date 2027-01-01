**Draft: depends on #2055, which must be merged first.** Until then the diff here also shows its three commits; only the last commit, "kernel locks: let KDEBUG mutexes spin and compete, too", belongs to this PR.

#2055 lets mutexes spin briefly instead of sleeping at once, but only in kernels built without KDEBUG. The x86 nightlies are built with it (KDEBUG_LEVEL 2), so they keep the old mutex. This gives them the same algorithm. On a VM with 4 CPUs, page faults from 2 or 4 threads get more than 100 times faster.

## What changes

- **Before:** an unlock handed the mutex straight to the first sleeping thread. Every contended unlock cost a thread switch, and the mutex stayed taken until that thread ran.
- **Now:** a thread that finds the mutex taken spins for about 25 us while the holder is running. An unlock frees the mutex and wakes the first waiter, which then competes for it. A waiter that loses twice is handed the mutex, so nobody waits forever.
- All KDEBUG checks stay, and every operation still takes the mutex's spinlock.
- `struct mutex` keeps its size on x86: the new counter uses former padding.

## Known limits

- Waiting threads use more CPU time while they spin. On the 32-bit VM, with the first version of this commit, 4 threads that took turns holding a mutex for 50 us used about 0.9 s of extra CPU time per second in total, against 0.54 s before, and took the mutex 1.8 times as often.
- Kernel modules should be rebuilt together with the kernel, as always. A mutex initialised by an older module can have garbage in the former padding.

## Revert plan

Revert the last commit. #2055 works without it. Nothing on disk and no userland interface changes.

## How this was tested

Kernels at KDEBUG_LEVEL 2 on the same base (main d3639d9006), the running kernel checked by checksum before each run. Page faults per second, all threads together, median of 5 runs:

| x86_64 VM, 4 CPUs | main | with #2055 | with this |
|---|---|---|---|
| 1 thread | 269,000 | 268,000 | 396,000 |
| 2 threads | 3,100 | 3,300 | 389,000 |
| 4 threads | 3,100 | 3,400 | 554,000 |
| 2 processes | 50,000 | 40,000 | 371,000 |
| 4 processes | 21,000 | 19,000 | 598,000 |

Single runs vary a lot (4 threads with this: 152,000 to 573,000), so the 1 thread row shows no reliable difference.

| x86_gcc2h VM, 2 CPUs, first version of this commit | main | with #2055 | with this |
|---|---|---|---|
| 2 threads | 5,300 | 6,300 | 347,000 |
| 4 threads | 4,300 | 4,400 | 350,000 |
| 4 processes | 18,000 | 16,000 | 376,000 |

- **Two versions:** in the first version, a thread that lost the race for a freed mutex went to sleep at once. With 4 threads on 4 CPUs that reached only about 74,000 to 80,000 faults/s. Now it keeps spinning until its 25 us are over.
- **Lock test:** a [test driver](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/mtxhold.cpp) takes one mutex from 1 to 8 threads and holds it for 1 to 1000 us, with and without timeouts. No two threads ever held it together and no update was lost, with either version.
- **Load:** 15-minute rounds of a stress-ng mix (fork, vfork, pthread, mutex, sem, mmap, vm, dentry, dir, poll, with `--verify`). First version: 2 of 2 passed on x86_64 and 2 of 2 on x86_gcc2h, no panics, and `checkfs` found no errors. This version: 1 of 1 so far on x86_64.
- **Results:** [x86_64, first version](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/x86_64-first-version.txt), [x86_64, this version, still running](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/x86_64-new-version-partial.txt), [x86_gcc2h, first version](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/x86_gcc2h-first-version.txt).

**Still to do before this is ready:** this version on x86_gcc2h, longer load runs, real hardware, and arm64 beyond the CI.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
