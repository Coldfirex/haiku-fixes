Port of air/OS commit [bffd3e0](https://github.com/airos-works/haiku/commit/bffd3e09648129f74e2e97c850573db16b001f5c) by jmgasper. The commit keeps him as author.

A contended `pthread_mutex`, and libroot's own `mutex`, cost a system call, a sleep and a wake-up per lock. That `mutex` sits under malloc's pools, the `pthread_rwlock` structure lock and the private `rw_lock` that app_server's `MultiLocker` uses. The cause was the unlock path:
- Unlocking with a waiter handed the mutex to the first sleeper, which still had to be scheduled.
- The unlocking thread came back for the mutex at once, found it taken, and went to sleep itself.
- From then on every critical section was separated by a wake-up: a lock convoy.

On an 8-CPU laptop, 2 threads sharing a `pthread_mutex` did 280k lock/unlock pairs per second together, against 3.6M for one thread alone. app_server's throughput fell from 4 to 8 clients.

With this change:
- **Kernel:** `_kern_mutex_unblock()` takes a new flag, `B_USER_MUTEX_UNBLOCK_RELEASED`. With it, one waiter is woken to compete for the released mutex instead of being handed it. If a running thread took the mutex first, the waiter sleeps again. A waiter that loses twice counts as starving, and while any waiter is starving, unlocks hand the mutex over as before. Without the flag nothing changes; condition variables, barriers and older libroot binaries don't pass it.
- **libroot:** `pthread_mutex_unlock()`, `__mutex_unlock()`, the `pthread_rwlock` structure lock and `cond_wait()` pass the flag. The lock side takes a free mutex with a compare-and-swap that keeps the WAITING bit. With more than one CPU, it polls a held mutex for up to 4 us before sleeping (`user_mutex_spin.h`).
- `LocalRWLock` moves into an anonymous namespace, so its member functions no longer leak into libroot's exports as weak symbols.
- The runtime loader, which links libroot's `mutex.o`, gets a `system_time()`. Its CPU count is 1, so it never polls.
- strace knows the new flag.
- The new test, `src/tests/system/libroot/posix/pthread_mutex_contention_test`, is in #1477, stacked on this PR. It was split out to keep this one under the 1,000-line limit.

Changes from the air/OS commit:
- The x86 pause is inline assembly, because gcc2 has no `__builtin_ia32_pause()`.
- `user_mutex_spin.h` has an SPDX line, and its copyright line names the author.
- The test is in a separate PR (#1477).

## Found by / Other systems

- **Found by:** a scaling audit. app_server's throughput halved from 4 to 8 clients with the CPUs mostly idle, and a benchmark of the lock behind it showed contended locks running at a fraction of single-thread speed.
- **Other systems:** glibc's adaptive mutexes spin before sleeping, and its futex unlock wakes a waiter without handing it the lock. FreeBSD's `umtx` and macOS's `os_unfair_lock` don't hand off either. Haiku has the same hand-off as RenkuOS.
- **Haiku forks:** air/OS has this since 2026-11-27. R5OS is porting it in its open PR #5474.
- **Related:** #1038 (DruSatori) changes `user_mutex_sem_release()` in the same file. It's a different function, and the two apply in either order.

## Revert plan

Revert 14900d0a00 (#1477 can stay: its test passes without this change). The new flag is only ever passed by libroot, and a kernel that doesn't know it ignores it, so the kernel and libroot halves don't depend on each other: either can be reverted alone.

## How this was tested

Machines:
- **Laptop:** i7-7700HQ, 8 CPUs, on the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- **VM 109:** 2-vCPU x86_gcc2 hybrid VM on the nightly built 2026-12-06 (same build number, package revision 1).

For each machine, kernel, libroot and runtime_loader were built twice from main f3139561f5, once without and once with this change; on VM 109 the x86 secondary libroot was built too. Each build was installed in place of the system `haiku` package (and `haiku_x86` on VM 109) and booted.

`mtxbench`: N threads lock, work 100 ns, unlock, work 200 ns. Operations per second (all threads):

| | without | with |
|---|---|---|
| laptop, `pthread_mutex`, 2 / 4 / 8 threads | 280k / 382k / 1.04M | 5.56M / 3.77M / 4.86M |
| laptop, `pthread_rwlock` 1/8 writes, 8 threads | 136k | 542k |
| laptop, malloc+free, 8 / 16 threads | 12.6M / 5.6M | 15.0M / 11.4M |
| laptop, cond ring (broadcast), 4 / 8 threads | 205k / 58k | 249k / 83k |
| VM 109 gcc2, `pthread_mutex`, 2 threads | 91k | 6.12M |
| VM 109 x86 gcc 15, `pthread_mutex`, 2 threads | 75k | 6.41M |
| VM 109 gcc2 / x86, malloc+free, 4 threads | 6.7M / 7.9M | 8.7M / 10.5M |

Single-thread figures are unchanged within noise. app_server, 8 clients each doing 3 s of round trips on the laptop:
- `BScreen(window).Frame()`: 91k → 261k ops/s;
- `DrawBitmap`: 60k → 185k ops/s.

`pthread_mutex_contention_test` (from air/OS, now in #1477) passes on both builds, on the laptop and on VM 109 (gcc2). It covers:
- normal, errorcheck and recursive mutexes, and libroot's `mutex`;
- 16 threads on 64 mutexes;
- condvar signal, broadcast and 1 ms timed waits;
- rwlocks and timed locks;
- 100 rounds of killed waiters;
- a starvation check next to two busy lockers;
- process-shared mutexes across 4 teams.

With the change, on the laptop, libroot's `mutex` costs 40 ns per lock instead of 1175, and the longest wait in the starvation check drops from 1043 us to 38 us.

Stress, both machines, both builds, no failures:
- `stress-ng --pthread --malloc --sem --mutex --fork -t 120`;
- 30 s of `BLooper` churn and `BMessenger` locking from 8 threads (4 on VM 109) next to `fork()`/`exec()`.

In the mixed stress-ng run the `sem` stressor did fewer operations with the change. Run alone, over 1, 2, 4 and 8 instances on alternating boots, it is the same on both builds (8 instances: 4.18M and 4.10M without, 4.20M and 4.14M with). In the mix, the `mutex` stressor did 2.5 times more work and took the CPU time.

## Known limits

- The poll time is fixed at 4 us. That is longer than a typical critical section and shorter than a sleep and wake-up; it isn't tuned per machine.
- air/OS measured a 4-thread condition-variable broadcast ping-pong as slower in their VM. On RenkuOS the broadcast ring above got faster on both machines, but other wake-all patterns may behave differently.
- Tested on x86_64 and x86 (gcc2 and gcc 15) only. I did not build the arm64, riscv64 and other paths of `user_mutex_spin.h`; air/OS built arm64 but did not run it.

Assisted-by: Claude Opus 5.5

