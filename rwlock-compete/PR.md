**Draft: depends on #2055 and #2738, which must be merged first.** Until then the diff here also shows their five commits; only the last commit, "kernel locks: let rw_lock writers compete for the lock", belongs to this PR. The policy check fails on its 1000-line cap for the same reason: this PR alone changes 388 lines.

When several processes create and delete memory areas or start programs at the same time, they get much slower together than one process is alone. They queue for two kernel read/write locks, and every time such a lock changes hands a sleeping thread has to be woken first. With this change, 4 processes on a VM with 8 CPUs create and delete areas about 10 times as fast, and start programs about 2.5 times as fast. On a laptop with 4 cores (8 threads) the gain is smaller: 2.4 and 1.45 times.

The change is ported from air/OS (efabfee08d, by jmgasper), with a few differences listed below.

## What changes

- **Before:** unlocking handed the lock to the writer at the head of the queue, which was asleep. Until it ran, everybody else queued up behind it and later got the lock the same way.
- **Now:** unlocking releases the lock and wakes that writer, which competes for it with the threads that are running. If it loses twice, or is not back within 2 ms, the next unlock hands it the lock, so it cannot be passed over forever.
- Waiting readers are still given the lock directly, all together.
- A reader may take a released lock before the woken writer only when no other reader is queued, or when that writer was woken at least 25 us ago. While the writer is on its way, other readers may join those that have the lock, for at most 2 ms.
- A reader that finds a running writer spins for up to 25 us before it sleeps. Writers did that already, but only while nobody was queued; now they do it with a queue, too.
- `_rw_lock_read_lock_with_timeout()` always takes the spinlock after waiting. Before, it could return while the unlocking thread still used the waiter on its stack.
- `struct rw_lock` keeps its size and layout.

**Different from air/OS:** woken writers and spinning readers use the counter and the loop in `rw_lock_destroy()` that #2055 adds for spinning writers, `rw_lock_destroy()` marks a waiter as destroyed only after its last write to it, and the 2 ms limit and the rule for readers are new. Without that limit a low priority writer waited up to 1.96 s in the test below.

**Other open PR:** #1770 changes `rw_lock_write_lock()` in the same file to assert that the holder is already set after waiting. This change sets it there, so the two fit together, but whichever is merged second needs a small rebase.

## Known limits

- **Slower when the lock is held for long and there are few writers.** In the x86_64 VM, with 10% writes and the lock held for 200 us each time, throughput fell by 10% with 2 threads, 18% with 4 and 5% with 8. With 1% writes it fell by 2 to 7%. On the x86_gcc2h VM it fell by 11% with 2 threads and 7% with 4 at 10% writes. On the laptop no case lost more than 6% (50% writes, 200 us, 2 threads). Handing over sooner when the lock is held for long won back 2 to 10% at 10% writes, but cost 3 to 15% with more writes, so it is not included ([diff](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/long-hold-experiment.diff), [results](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/lock-test-x86_64-long-hold-experiment.txt), made with the first version of this PR: "rwc" is the PR, "rwe" the experiment).
- **A low priority writer among busy real-time threads can wait longer.** Its longest wait per run, as median and maximum: 0.9 and 3.7 ms before, 2.4 and 5.7 ms now on 2 CPUs; 2.9 and 4.1 ms before, 4.6 and 5.1 ms now on 8 CPUs; 0.2 and 0.6 ms before, 3.2 and 4.4 ms now on the laptop. In other runs on 8 CPUs it once reached 29 ms, and 38 ms with the first version. The 2 ms limit is only checked when the lock is unlocked, and the writer still needs a CPU afterwards.
- Waiting threads use more CPU time while they spin.

## Revert plan

Revert the last commit. #2055 and #2738 work without it. Nothing on disk and no interface changes.

## How this was tested

Unless noted, the kernels used here are at KDEBUG_LEVEL 2, like the x86 nightlies, on main d3639d9006. "Before" is that with #2055 and #2738. The kernels took turns over 4 boots, and the running kernel was checked by checksum after each boot. Everything was repeated after the rule for readers was added, except the run without KDEBUG.

- **Cause:** in kernel debugger samples of 8 processes that create and delete areas, nearly all waited for the "areas tree" lock ([sample](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/debugger-sample-areas.txt)). With 8 processes that start programs it was the "area->cache" lock ([sample](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/debugger-sample-programs.txt)).
- **Speed:** operations per second of all processes together, median of 8 runs ([x86_64](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/x86_64-8-cpus.txt), [x86_gcc2h](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/x86_gcc2h-2-cpus.txt), there "t2f" is before and "rwc" is this PR; [test program](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/areap.c)):

| | x86_64, 8 CPUs, before | x86_64, 8 CPUs, now | x86_gcc2h, 2 CPUs, before | x86_gcc2h, 2 CPUs, now |
|---|---|---|---|---|
| Create and delete an area, 1 process | 126,600 | 124,300 | 191,400 | 189,200 |
| 4 processes | 3,060 | 32,100 | 2,640 | 65,000 |
| 8 processes | 2,150 | 16,000 | 2,470 | 21,800 |
| Start a program, 1 process | 571 | 557 | 436 | 429 |
| 4 processes | 186 | 469 | 180 | 596 |
| 8 processes | 76 | 309 | 98 | 646 |

With 1 process the ranges of the single runs overlap.

- **Page faults:** no reliable difference. The 4 boots above showed up to 22% fewer page faults on x86_64, so that was measured again over 12 boots that took turns, 20 runs per kernel ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/lock-test-x86_64.txt)). There, 1 process went from 303,100 to 317,600 per second, 4 processes from 694,900 to 662,600, 8 processes from 630,500 to 606,200, and 8 threads of one process from 168,800 to 166,600. The ranges overlap in all of these. On x86_gcc2h they overlap, too.
- **Lock test:** a [test driver](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/rwhold.cpp) uses one lock from 1 to 8 threads with 1 to 100% writes and holds it for 1 to 200 us. A writer never shared the lock with anyone, and no update was lost, on any machine. Throughput now compared with before, x86_64 with 8 CPUs, median of 4 runs per kernel in the same 12 boots ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/lock-test-x86_64.txt), there "old" is the first version of this PR):

| Writes, time held | 2 threads | 4 threads | 8 threads |
|---|---|---|---|
| 100%, 1 us | 54x | 46x | 53x |
| 100%, 20 us | 8.6x | 4.8x | 5.5x |
| 100%, 200 us | 1.25x | 1.45x | 1.20x |
| 50%, 1 us | 54x | 19x | 18x |
| 50%, 20 us | 5.2x | 2.98x | 2.75x |
| 50%, 200 us | 1.04x | 1.12x | 1.11x |
| 10%, 1 us | 2.21x | 4.8x | 4.5x |
| 10%, 20 us | 1.63x | 1.52x | 1.59x |
| 10%, 200 us | 0.90x | 0.82x | 0.95x |
| 1%, 1 us | 1.10x | 2.32x | 1.61x |
| 1%, 20 us | 1.07x | 1.09x | 1.16x |
| 1%, 200 us | 0.98x | 0.98x | 0.93x |

- **Real hardware:** Dell XPS 15 9560 (Core i7-7700HQ, 4 cores, 8 threads), the same comparison on main bec45c8f90 over 4 alternating boots. Median of 8 runs ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/laptop-x86_64.txt), there "mtx" is before and "rw" is this PR):

| | Before | Now |
|---|---|---|
| Create and delete an area, 1 process | 172,400 | 176,800 |
| 4 processes | 129,400 | 311,400 |
| 8 processes | 92,000 | 163,900 |
| Start a program, 1 process | 4,757 | 4,750 |
| 4 processes | 7,030 | 10,185 |
| 8 processes | 3,705 | 5,118 |

With 1 process the ranges overlap. Lock test on the laptop, now compared with before, median of 6 runs per kernel:

| Writes, time held | 2 threads | 4 threads | 8 threads |
|---|---|---|---|
| 100%, 1 us | 1.00x | 2.22x | 1.91x |
| 100%, 20 us | 1.00x | 1.08x | 1.08x |
| 100%, 200 us | 1.00x | 1.05x | 1.05x |
| 50%, 1 us | 1.04x | 1.80x | 1.39x |
| 50%, 20 us | 1.04x | 1.15x | 1.14x |
| 50%, 200 us | 0.94x | 1.06x | 1.13x |
| 10%, 1 us | 1.02x | 1.18x | 1.08x |
| 10%, 20 us | 1.03x | 1.02x | 1.06x |
| 10%, 200 us | 0.96x | 0.98x | 1.05x |
| 1%, 1 us | 1.01x | 1.02x | 1.02x |
| 1%, 20 us | 1.00x | 1.00x | 1.01x |
| 1%, 200 us | 0.99x | 0.99x | 1.01x |

- **Why the rule for readers:** the first version of this PR let every reader take a released lock. On the laptop that made the lock test up to 30% slower with 8 mostly reading threads ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/laptop-x86_64-before-reader-rule.txt)). Readers went first one by one while the others stayed queued behind the writer. A kernel in which the parts of this change can be switched at run time showed it ([results](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/reader-rule-variants.txt), [diff](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/reader-rule-variants.diff)): with no reader allowed to go first the slowdown was gone, but so was most of the gain when starting programs. The rule used here keeps both.
- **Starvation:** as many priority 100 threads as CPUs use the lock while one priority 5 writer wants it. Without the 2 ms limit it waited up to 1.96 s; for the waits with it see the known limits.
- **Destroying and timeouts:** 300 locks were destroyed per run while 6 threads each wanted them; every thread came back, on both VMs and the laptop. Readers with a timeout also work. The kernel before this change panics in that part of the test ([panic](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/before-panic-timed-reader.txt)), so the comparisons above were made without it.
- **Load:** 30 minutes of stress-ng (fork, vfork, pthread, mutex, sem, mmap, dentry, dir, poll, with `--verify`) passed on each VM, and six bursts of 60 seconds on the laptop. No panics, and `checkfs` found no errors.
- **Without KDEBUG:** the first version of this PR was also compared on x86_64 with both kernels at KDEBUG_LEVEL 1 ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/x86_64-without-kdebug.txt)). With 4 and 8 processes, creating and deleting areas went from 1,800 to 22,800 and from 1,500 to 12,300 per second, and starting programs from 132 to 324 and from 62 to 272. The lock test was slower only with 200 us holds, by 2 to 13%. 30 minutes of stress-ng passed.

**Still to do before this is ready:** #2055 and #2738 have to be merged. arm64 was not tested.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
