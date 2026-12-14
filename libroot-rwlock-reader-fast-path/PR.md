# libroot: let rw_lock readers in without taking the mutex

libroot's private `rw_lock` (`headers/private/shared/locks.h`) took its internal mutex on every `rw_lock_read_lock()` and `rw_lock_read_unlock()`. Readers that never conflict therefore queued behind each other on that mutex, and once one of them slept on it, every later locker went through the kernel's hand-off queue as well. With 4 threads that only take read locks, a lock and unlock pair with 1 us of work between them ran at 0.16M/s, against 3.4M/s for the same loop around an atomic counter.

app_server takes such read locks on every request: `Desktop`'s window and screen locks are `MultiLocker`s, which are this `rw_lock`. libbe's `BLooperList` uses the same lock. Most of the app_server cost came from the hand-off convoy in the mutex underneath, which the user-mutex change (PR USER-MUTEX-PR) fixes; with that change in place, read lock + unlock from 8 threads still runs at 3.7M/s, against 6.3M/s here. This change takes the remaining cost: readers that meet no writer don't touch the mutex at all.

This change uses the counting scheme of the kernel's `rw_lock` (`src/system/kernel/locks/lock.cpp`):
- **Readers** add 1 to a new `count` field and are done, unless a writer has added `RW_LOCK_WRITER_COUNT_BASE`.
- **Writers, and readers that meet one,** take the mutex and queue as before. The waiter queue and the `active_readers`/`pending_readers` bookkeeping are ported from the kernel.

Behaviour is unchanged:
- writers still go before new readers;
- a writer may still take read locks;
- nested write locks still work.

The struct keeps its size and its `holder` field, which `MultiLocker` and `BLooperList` read.

## Found by / Other systems

- **Found by:** a scaling audit. An app_server client benchmark (`appscal`) collapsed past 4 clients. The same round trips over plain ports or pipes scaled to 8. A read-lock microbenchmark (`rwbench`) then isolated the lock.
- **Other systems:** glibc's `pthread_rwlock` (since 2.25) and FreeBSD's libthr `urwlock` both let uncontended readers in with one atomic operation on the lock word. Haiku has the same libroot `rw_lock` as RenkuOS. `pthread_rwlock` in RenkuOS has the same mutex-per-read-lock design; that is not changed here.
- **Haiku forks:** air/OS (`airos-works/haiku`) keeps this `rw_lock.cpp` unchanged and fixes the mutex underneath instead (`bffd3e096`, ported to RenkuOS in PR USER-MUTEX-PR). R5OS is porting that change in its open PR #5474.

## Revert plan

Revert 07c44a1bd5 (`headers/private/shared/locks.h`, `src/system/libroot/os/locks/rw_lock.cpp`). Nothing else changes with it. The struct size and the offset of `holder` are the same in both versions, so binaries built against either header work with either libroot. They only use the lock through the libroot functions and `RW_LOCK_INITIALIZER`.

## How this was tested

Machines:
- **Laptop:** i7-7700HQ, 8 CPUs, on the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- **VM 108 (x86_64) and VM 109 (x86 gcc2 hybrid):** 2-vCPU VMs on the nightly built 2026-12-06 (same build number, package revision 1).

**Lock-level, main's `rw_lock.cpp` against this one.** Each version is compiled into the test programs (`rwbench`, `rwstress`) with the same headers, so the A/B compares only the lock. Read lock + unlock with 1 us of work outside the lock, ops/s at 1 / 2 / 4 / 8 threads, laptop:

| | 1 | 2 | 4 | 8 |
|---|---|---|---|---|
| main | 0.95M | 0.22M | 0.16M | 0.35M |
| this change | 0.98M | 1.84M | 3.37M | 6.30M |
| atomic counter (ideal) | 0.98M | 1.79M | 3.34M | 6.31M |

With 200 ns of work outside the lock: 4.3M / 0.14M / 0.56M / 1.16M against 4.6M / 8.5M / 14.6M / 23.0M. On the VMs, at 2 threads with 200 ns:
- x86 gcc2: 38k → 8.9M ops/s;
- x86 gcc 15: 46k → 10.2M ops/s.

**Correctness: `rwstress`.** Reader and writer threads (8/1, 4/4, 1/8, 16/2, 2/16, 8/8), 60 s each, check two things:
- no reader is inside while a writer is;
- no writer is inside while another one is.

Writers also nest write locks, take read locks while write-locked, and release them in either order (write-to-read downgrade). A signal thread interrupts waiting threads about 4800 times a second. All runs passed on the laptop (x86_64), and on VM 109 with gcc2 and with x86 gcc 15. A 10-minute 12/4 soak passed on all three.

The test catches real bugs. Two deliberately broken versions both fail:
- readers ignoring a single writer: `FAIL: writer inside with reader`, or a deadlock caught by the timeout;
- a writer's unlock that forgets `pending_readers`: hangs every time.

**app_server end to end, laptop.** libroot was built twice from the same tree (main f3139561f5), without and with this change. Each was placed in `/boot/system/non-packaged/lib` and the laptop rebooted, with app_server verified (`listimage`) to load it. N clients each did 3 s of round trips. Operations/s at 1 / 2 / 4 / 6 / 8 clients:

| mode | without | with |
|---|---|---|
| `BScreen(window).Frame()` | 55k / 103k / 171k / 143k / 68k | 56k / 103k / 188k / 230k / 251k |
| `DrawBitmap` 64x64 + `Sync` | 38k / 77k / 134k / 124k / 59k | 37k / 81k / 138k / 167k / 186k |
| `DrawString` + `Sync` | 37k / 67k / 164k / 155k / 125k | 37k / 67k / 138k / 128k / 129k |

Text drawing does not gain; it is limited by something else, outside this change.

**On top of the user-mutex change (PR USER-MUTEX-PR).** The same laptop booted test packages (kernel, libroot, runtime_loader) built from main f3139561f5: one with the user-mutex change, one with both. Results:
- read lock + unlock with 1 us of work, libroot's system `rw_lock`, 8 threads: 3.73M → 6.37M ops/s (atomic counter: 6.31M);
- app_server is unchanged by this change once the mutex is fixed: frame 261k / 255k, bitmap 185k / 188k at 8 clients;
- with both changes, `pthread_mutex_contention_test`, the `BLooper`/`fork()` stress and `stress-ng --pthread --malloc --sem --mutex --fork -t 120` all pass.

**Stability.** The patched libroot stayed installed on the laptop through 10 reboot cycles. Each cycle rebooted with `shutdown -r`, checked that app_server had loaded it, ran the three app_server benchmarks at 8 clients, ran 15 s of `BLooper` creation and `BMessenger` locking from 8 threads alongside `fork()`/`exec()`, and opened and quit StyledEdit, DeskCalc, ShowImage and Terminal. All cycles completed; every app quit cleanly. At 8 clients the frame and bitmap figures held at 246k-263k and 182k-190k across the cycles. On VM 109, a gcc2 libroot built with this change ran as the system libroot through three reboots, with the same `BLooper`/`fork()` stress and app checks passing.

The first time the patched libroot was installed on the laptop, the laptop froze during the `shutdown -r` that followed: ping answered, ssh was refused, the GUI was frozen, and there was nothing in the log. That has not happened again:
- a VM 108 run under a snapshot (a control boot, then a diagnostic build that logs any `rw_lock` wait over 3 s);
- two more laptop reboots with the diagnostic and the real build, with no wait over 3 s logged;
- the soak above.

The same laptop hung twice that day with no patch installed, once under the system profiler and once during a build.

Assisted-by: Claude Opus 5.5
