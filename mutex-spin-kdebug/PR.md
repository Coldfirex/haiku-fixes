# kernel locks: let KDEBUG mutexes spin and compete, wake one waiter at a time

**Draft: depends on #2055, which must be merged first.** Until then the diff here also shows its three commits; only the last two commits, "kernel locks: let KDEBUG mutexes spin and compete, too" and "kernel locks: wake one mutex waiter at a time", belong to this PR.

#2055 lets mutexes spin briefly instead of sleeping at once, but only in kernels built without KDEBUG. The x86 nightlies are built with it (KDEBUG_LEVEL 2), so they keep the old mutex. The first commit gives them the same algorithm. The second improves it for both kinds of kernel when more threads than about 4 want the same mutex. On a VM with 4 CPUs, page faults from 2 or 4 threads get more than 100 times faster.

## What changes

- **Before:** an unlock handed the mutex straight to the first sleeping thread. Every contended unlock cost a thread switch, and the mutex stayed taken until that thread ran.
- **Now:** a thread that finds the mutex taken spins for about 25 us while the holder is running. An unlock frees the mutex and wakes the first waiter, which then competes for it. While a woken waiter is still on its way, further unlocks don't wake another one, for at most 1 to 2 ms. A waiter that loses twice is handed the mutex, so nobody waits forever.
- No wake-up is skipped while a thread that queued up as a real-time one is waiting, and a waiter whose timeout expires takes the mutex if it is free.
- All KDEBUG checks stay, and every operation still takes the mutex's spinlock.
- `struct mutex` keeps its size on x86: the new counter and the time stamp use former padding.
- The change is over 400 lines because the debug and the release version are separate code in the same file and both need it.

## Known limits

- If a woken thread gets no CPU and nobody else uses the mutex in the meantime, the waiters behind it sleep until it has run, even if the mutex is free and one of them has a higher priority. Real-time threads are exempt, but only if they were real-time when they queued up. With #2055 alone the next unlock would wake another waiter. On main the mutex is handed straight to the first waiter, so the others wait for that thread there, too.
- On a mutex that real-time threads also use, the gain of the second commit can be lost for as long as its queue doesn't run empty.
- With many more threads than CPUs the second commit can cost a little: 8 threads on 2 CPUs got about 12% fewer page faults per second. With 1 to 4 threads there was no difference.
- Waiting threads use more CPU time while they spin. On the 32-bit VM (2 CPUs), 4 threads that took turns holding a mutex for 50 us used about 1.0 s of extra CPU time per second in total, against 0.6 s before, and took the mutex 1.9 to 2 times as often. On the 64-bit VM (4 CPUs) the same test used about 1.7 s; it was not run on main there.
- Kernel modules should be rebuilt together with the kernel, as always. A mutex initialised by an older module can have garbage in the former padding.

## Revert plan

Revert the last two commits, or only the last one to go back to waking a waiter at every unlock. #2055 works without them. Nothing on disk and no userland interface changes.

## How this was tested

### Second commit

Three kernels on the same base: with #2055 and the first commit ("first commit"), with the second commit, and, to show that the test finds the problem, an earlier version of the second commit without its two fixes for waiting threads. The speed comparison below uses only the first two. Page faults per second, all threads together, median:

| x86_64 VM, 8 CPUs | with KDEBUG, first commit | with KDEBUG, second commit | without KDEBUG, #2055 | without KDEBUG, second commit |
|---|---|---|---|---|
| 1 thread | 338,000 | 336,000 | 359,000 | 345,000 |
| 2 threads | 276,000 | 277,000 | 347,000 | 324,000 |
| 3 threads | 288,000 | 288,000 | 342,000 | 338,000 |
| 4 threads | 310,000 | 299,000 | 352,000 | 347,000 |
| 8 threads | 16,000 | 165,000 | 17,000 | 189,000 |

Each number comes from 24 runs in 4 boots; the kernels took turns over 8 boots. Single runs vary a lot (2 threads without KDEBUG: 243,000 to 581,000), so the rows for 1 to 4 threads show no reliable difference.


- **2 CPUs:** x86_gcc2h at KDEBUG_LEVEL 2, measured the same way: 1 thread 327,000 with the first commit and 331,000 with the second, 2 threads 282,000 and 283,000, 4 threads 285,000 and 285,000, 8 threads 299,000 and 262,000.
- **Why a time limit:** a first attempt limited the skipped wake-ups by number (64 unlocks) and reached only 48,000 to 79,000 faults/s with 8 threads. The limit is now 1 to 2 ms.
- **A waiter on a free mutex:** the version without the two fixes let a waiter run into its 100 ms timeout although the mutex was free, in every one of its 45 tries. This version got the mutex every time (120 of 120), ordinary waiters only about when their timeout expired, real-time waiters within 3.2 ms.
- **Priority 99 thread against a busy priority 110 thread:** on the 8 CPU VMs it sometimes needed more than 500 ms to get the mutex, with and without the second commit. The delay comes from the scheduler: on main the same happens with a semaphore instead of a mutex (16 of 60 tries). The thread is ready but waits for the CPU that the priority 110 thread keeps busy. At priority 115 it never happened. With a mutex, main was never late (0 of 60) and the first commit was in 27 of 60 tries, because main hands the mutex over and the busy thread then has to sleep, which frees its CPU.
- **Lock test:** no two threads ever held the mutex together and no update was lost. Destroying mutexes with waiters worked.
- **Load:** 15-minute rounds of the stress-ng mix below: 4 of 4 on x86_64 without KDEBUG, 4 of 4 on x86_gcc2h, 8 of 8 on x86_64 with KDEBUG. No panics, and `checkfs` found no errors.
- **Results:** [x86_64 without KDEBUG](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/one-waiter-x86_64-release.txt), [x86_64 with KDEBUG](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/one-waiter-x86_64-debug.txt), [x86_gcc2h](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/one-waiter-x86_gcc2h-debug.txt), [x86_64 with KDEBUG, alternating boots](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/one-waiter-x86_64-debug-alternating.txt), [x86_64 without KDEBUG, alternating boots](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/one-waiter-x86_64-release-alternating.txt), [x86_gcc2h, alternating boots](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/one-waiter-x86_gcc2h-alternating.txt), [semaphore and mutex probe](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/busy-realtime-thread-probe.txt).

### First commit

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

### Real hardware

A laptop (i7-7700HQ, 8 threads, 32 GB, NVMe) with #2055 and both commits at KDEBUG_LEVEL 2 on main bec45c8f90 ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/mutex-spin-kdebug/evidence/laptop-x86_64.txt)). In the lock test no two threads held the mutex together and no update was lost. Five 1-minute rounds of stress-ng (fork, pthread, mutex, mmap, fault, dentry) passed, with no panic and no `checkfs` errors. This was a light load, and there was no comparison with main, so it says nothing about speed. One of five priority 99 threads got the free mutex only after 65 ms, the others within 15 us; at priority 115 and above all had it within 21 us.

**Still to do before this is ready:** #2055 has to be merged. arm64 was only built by the CI.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
