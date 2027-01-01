**Draft: depends on #2055, which must be merged first.** Until then the diff here also shows its three commits; only the last commit, "kernel locks: let KDEBUG mutexes spin and compete, too", belongs to this PR.

#2055 lets mutexes spin briefly instead of sleeping at once, but only in kernels built without KDEBUG. The x86 nightlies are built with it (KDEBUG_LEVEL 2), so they keep the old mutex. This gives them the same algorithm. On a VM with 4 CPUs, page faults from 2 or 4 threads get more than 100 times faster.

## What changes

- **Before:** an unlock handed the mutex straight to the first sleeping thread. Every contended unlock cost a thread switch, and the mutex stayed taken until that thread ran.
- **Now:** a thread that finds the mutex taken spins for about 25 us while the holder is running. An unlock frees the mutex and wakes the first waiter, which then competes for it. A waiter that loses twice is handed the mutex, so nobody waits forever.
- All KDEBUG checks stay, and every operation still takes the mutex's spinlock.
- `struct mutex` keeps its size on x86: the new counter uses former padding.

## Known limits

- Waiting threads use more CPU time while they spin. On the 32-bit VM (2 CPUs), 4 threads that took turns holding a mutex for 50 us used about 1.0 s of extra CPU time per second in total, against 0.6 s before, and took the mutex 1.9 to 2 times as often. On the 64-bit VM (4 CPUs) the same test used about 1.7 s; it was not run on main there.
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

Single runs vary a lot (4 threads with this: 152,000 to 573,000), so the 1 thread rows show no reliable difference. In the x86_64 table, main and #2055 were measured in an earlier run on the same VM. On x86_gcc2h, #2055 alone was measured with the first version of this commit and stayed close to main.

| x86_gcc2h VM, 2 CPUs | main | with this |
|---|---|---|
| 1 thread | 327,000 | 383,000 |
| 2 threads | 6,600 | 386,000 |
| 4 threads | 5,000 | 372,000 |
| 2 processes | 27,000 | 430,000 |
| 4 processes | 13,000 | 510,000 |

- **Two versions:** in the first version, a thread that lost the race for a freed mutex went to sleep at once. With 4 threads on 4 CPUs that reached only about 74,000 to 80,000 faults/s. Now it keeps spinning until its 25 us are over.
- **Lock test:** a [test driver](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/mtxhold.cpp) takes one mutex from 1 to 8 threads and holds it for 1 to 1000 us, with and without timeouts. No two threads ever held it together and no update was lost, with either version.
- **Load:** 15-minute rounds of a stress-ng mix (fork, vfork, pthread, mutex, sem, mmap, vm, dentry, dir, poll, with `--verify`). 2 of 2 passed on x86_64 and 2 of 2 on x86_gcc2h, with each version. No panics, and `checkfs` found no errors.
- **Results:** [x86_64, first version](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/x86_64-first-version.txt), [x86_64, this version](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/x86_64-new-version.txt), [x86_gcc2h, first version](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/x86_gcc2h-first-version.txt), [x86_gcc2h, this version](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/x86_gcc2h-new-version.txt).

**Still to do before this is ready:** longer load runs, real hardware, and arm64 beyond the CI.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
