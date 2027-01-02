**Draft: depends on #2055 and #2738, which must be merged first.** Until then the diff here also shows their five commits; only the last commit, "kernel locks: let rw_lock writers compete for the lock", belongs to this PR. The policy check fails on its 1000-line cap for the same reason: this PR alone changes 357 lines.

When several processes create and delete memory areas or start programs at the same time, they get much slower together than one process is alone. They queue for two kernel read/write locks, and every time such a lock changes hands a sleeping thread has to be woken first. With this change, 4 processes on a VM with 8 CPUs create and delete areas about 11 times as fast, and start programs about 3 times as fast. On a laptop with 4 cores (8 threads) the gain is smaller: 2.4 and 1.4 times. Locks that are mostly read get slower there when all 8 threads use them, see the known limits.

The change is ported from air/OS (efabfee08d, by jmgasper), with a few differences listed below.

## What changes

- **Before:** unlocking handed the lock to the writer at the head of the queue, which was asleep. Until it ran, everybody else queued up behind it and later got the lock the same way.
- **Now:** unlocking releases the lock and wakes that writer, which competes for it with the threads that are running. If it loses twice, or is not back within 2 ms, the next unlock hands it the lock, so it cannot be passed over forever.
- Waiting readers are still given the lock directly, all together.
- A reader that finds a running writer spins for up to 25 us before it sleeps. Writers did that already, but only while nobody was queued; now they do it with a queue, too.
- `_rw_lock_read_lock_with_timeout()` always takes the spinlock after waiting. Before, it could return while the unlocking thread still used the waiter on its stack.
- `struct rw_lock` keeps its size and layout.

**Different from air/OS:** woken writers and spinning readers use the counter and the loop in `rw_lock_destroy()` that #2055 adds for spinning writers, `rw_lock_destroy()` marks a waiter as destroyed only after its last write to it, and the 2 ms limit is new. Without that limit a low priority writer waited up to 1.96 s in the test below.

**Other open PR:** #1770 changes `rw_lock_write_lock()` in the same file to assert that the holder is already set after waiting. This change sets it there, so the two fit together, but whichever is merged second needs a small rebase.

## Known limits

- **Slower on real hardware when 8 threads mostly read.** On the laptop, throughput in the lock test fell by 20 to 30% with 10% writes and by 8 to 16% with 1% writes, for all hold times. With 4 threads it fell only with 200 us holds (15% and 3%) and with 20 us at 10% writes (4%). The VMs did not show this for short holds. The cause is not known yet; this PR stays a draft until that is looked into.
- **Slower when the lock is held for long and there are few writers.** In the x86_64 VM, with 10% writes and the lock held for 200 us each time, throughput fell by 11% with 2 threads, 18% with 4 and 5% with 8. With 1% writes it fell by 2 to 9%. Handing over sooner when the lock is held for long won back 2 to 10% at 10% writes, but cost 3 to 15% with more writes, so it is not included ([diff](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/long-hold-experiment.diff), [results](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/lock-test-x86_64-long-hold-experiment.txt): "rwc" is this PR, "rwe" the experiment).
- **A low priority writer among busy real-time threads can wait longer.** On 2 CPUs its longest wait went from 0.8 to 7.8 ms. On 8 CPUs it went from 5.1 to 6.8 ms in one comparison; in an earlier run with this change, on another VM, it reached 38 ms. The 2 ms limit is only checked when the lock is unlocked, and the writer still needs a CPU afterwards.
- Waiting threads use more CPU time while they spin.

## Revert plan

Revert the last commit. #2055 and #2738 work without it. Nothing on disk and no interface changes.

## How this was tested

Unless noted, the kernels used here are at KDEBUG_LEVEL 2, like the x86 nightlies, on main d3639d9006. "Before" is that with #2055 and #2738. The kernels took turns over 4 boots, and the running kernel was checked by checksum after each boot. After these tests only two comments were reworded.

- **Cause:** in kernel debugger samples of 8 processes that create and delete areas, nearly all waited for the "areas tree" lock ([sample](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/debugger-sample-areas.txt)). With 8 processes that start programs it was the "area->cache" lock ([sample](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/debugger-sample-programs.txt)).
- **Speed:** operations per second of all processes together, median of 8 runs ([x86_64](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/x86_64-8-cpus.txt), [x86_gcc2h](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/x86_gcc2h-2-cpus.txt), there "t2f" is before and "rwc" is this PR; [test program](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/areap.c)):

| | x86_64, 8 CPUs, before | x86_64, 8 CPUs, now | x86_gcc2h, 2 CPUs, before | x86_gcc2h, 2 CPUs, now |
|---|---|---|---|---|
| Create and delete an area, 1 process | 133,800 | 128,700 | 190,600 | 188,600 |
| 4 processes | 2,800 | 30,600 | 2,100 | 73,100 |
| 8 processes | 1,600 | 12,100 | 2,600 | 87,600 |
| Start a program, 1 process | 363 | 507 | 372 | 535 |
| 4 processes | 124 | 400 | 163 | 580 |
| 8 processes | 58 | 312 | 84 | 609 |
| Page faults, 1 process | 311,900 | 316,900 | 303,100 | 321,800 |
| 4 processes | 657,400 | 647,300 | 462,300 | 417,500 |
| 8 processes | 572,400 | 587,600 | 401,200 | 390,300 |

The ranges of the single runs overlap for page faults and for 1 process, so those rows show no reliable difference. The exception is starting programs on x86_gcc2h, where 1 process was faster in every run.

- **Lock test:** a [test driver](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/rwhold.cpp) uses one lock from 1 to 8 threads with 1 to 100% writes and holds it for 1 to 200 us. A writer never shared the lock with anyone, and no update was lost, on either architecture. Throughput now compared with before, x86_64 with 8 CPUs, median of 8 runs per kernel ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/lock-test-x86_64.txt)). With 1 thread there is no difference.

| Writes, time held | 2 threads | 4 threads | 8 threads |
|---|---|---|---|
| 100%, 1 us | 53x | 46x | 55x |
| 100%, 20 us | 6.0x | 4.5x | 5.5x |
| 100%, 200 us | 1.24x | 1.48x | 1.21x |
| 50%, 1 us | 48x | 18x | 16x |
| 50%, 20 us | 5.9x | 3.0x | 2.7x |
| 50%, 200 us | 1.13x | 1.11x | 1.11x |
| 10%, 1 us | 2.2x | 4.6x | 4.5x |
| 10%, 20 us | 1.73x | 1.40x | 1.53x |
| 10%, 200 us | 0.89x | 0.82x | 0.95x |
| 1%, 1 us | 1.10x | 2.8x | 1.60x |
| 1%, 20 us | 1.07x | 1.07x | 1.16x |
| 1%, 200 us | 0.98x | 0.94x | 0.91x |
- **Starvation:** as many priority 100 threads as CPUs use the lock while one priority 5 writer wants it. Without the 2 ms limit it waited up to 1.96 s, with it at most 38 ms.
- **Destroying and timeouts:** 300 locks were destroyed per run while 6 threads each wanted them; every thread came back. Readers with a timeout also work. The kernel before this change panics in that part of the test ([panic](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/before-panic-timed-reader.txt)), so the comparison above was made without it.
- **Load:** 30 minutes of stress-ng (fork, vfork, pthread, mutex, sem, mmap, dentry, dir, poll, with `--verify`) passed on each architecture. No panics, and `checkfs` found no errors.

- **Without KDEBUG:** the x86_64 comparison was repeated with both kernels at KDEBUG_LEVEL 1, over 4 boots ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/x86_64-without-kdebug.txt)). The result is the same: with 4 and 8 processes, creating and deleting areas went from 1,800 to 22,800 and from 1,500 to 12,300 per second, and starting programs from 132 to 324 and from 62 to 272. The lock test ran twice per kernel. It is again slower only with 200 us holds: by 4% with 2 threads and 13% with 4 at 10% writes (no difference with 8), and by 2 to 7% at 1% writes. The longest wait of the low priority writer was 4.0 ms before and 6.3 ms now. The destroy and timeout tests and another 30 minutes of stress-ng passed, without panics, and `checkfs` found no errors.

- **Real hardware:** Dell XPS 15 9560 (Core i7-7700HQ, 4 cores, 8 threads), the same comparison on main bec45c8f90 at KDEBUG_LEVEL 2, over 4 alternating boots. Median of 8 runs ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/laptop-x86_64.txt)):

| | Before | Now |
|---|---|---|
| Create and delete an area, 1 process | 172,700 | 184,100 |
| 4 processes | 127,800 | 305,600 |
| 8 processes | 92,200 | 151,200 |
| Start a program, 1 process | 4,785 | 4,759 |
| 4 processes | 7,015 | 9,820 |
| 8 processes | 3,726 | 5,702 |

With 1 process the ranges overlap. Lock test on the laptop, now compared with before, median of 6 runs per kernel, no lost updates. With 1 thread there is no difference.

| Writes, time held | 2 threads | 4 threads | 8 threads |
|---|---|---|---|
| 100%, 1 us | 1.00x | 2.24x | 1.95x |
| 100%, 20 us | 1.00x | 1.08x | 1.08x |
| 100%, 200 us | 1.00x | 1.05x | 1.05x |
| 50%, 1 us | 1.02x | 1.77x | 1.12x |
| 50%, 20 us | 1.04x | 1.09x | 0.99x |
| 50%, 200 us | 0.94x | 0.91x | 0.92x |
| 10%, 1 us | 1.01x | 1.16x | 0.70x |
| 10%, 20 us | 1.02x | 0.96x | 0.80x |
| 10%, 200 us | 0.94x | 0.85x | 0.74x |
| 1%, 1 us | 1.00x | 1.01x | 0.84x |
| 1%, 20 us | 1.00x | 0.99x | 0.92x |
| 1%, 200 us | 0.99x | 0.97x | 0.92x |

An [earlier run](https://github.com/Coldfirex/haiku-fixes/blob/main/rwlock-compete/evidence/laptop-x86_64-first-run.txt) with one boot per kernel also did the destroy and timeout tests and six 60 second bursts of stress-ng with this change. All passed, without panics, and `checkfs` found no errors. The longest wait of the low priority writer was 0.1 to 0.6 ms before and 2.6 to 3.4 ms now.

**Still to do before this is ready:** the slowdown with 8 mostly reading threads on real hardware has to be looked into, and #2055 and #2738 have to be merged. arm64 was not tested.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
