# Performance and scaling audit (session 4b00da, started 2026-12-12)

User request 2026-12-12: "continue to search/audit for major performance and scaling
bottlenecks through the entire system. Don't duplicate previous work or merged/open PRs."

Out of scope because already covered: #1034 (malloc pools), #1110 (generic syscall lock,
Wine), #1125/#1124 (app_server compositing), net throughput series (tcp-local-throughput,
udp-*; alan-53), scheduler/SMP (smp-audit, sched-* PRs), page writer (#960 / page-writer-fair-quota),
resolver cache (#1277). Every finding below was checked against all 1234 RenkuOS/Source PRs
(open, merged, closed) on 2026-12-12 and against haiku/master: none fixes it, Haiku has the
same code.

## Method

`bench/scal.c`: 31 operations, each worker on its own private objects (own file, own fd, own
port, ...), run with 1, 2, 4 and 8 workers, as threads of one team (`scal`) and as separate
processes (`scal -p`). Per-worker rate staying flat = scales; total rate flat or falling =
serialised on a shared lock. Threads-only collapse = per-team lock; collapse in both modes =
global lock. Laptop (Dell XPS 15 9560, i7-7700HQ, 4 cores / 8 threads), stock nightly
haiku-r1~beta6_hrev60072_2027-18 (KDEBUG_LEVEL 2, as shipped), files in cache.

Fixes are A/B tested against a kernel built from the same tree (main f3139561f5), repacked
into the 2027-18 haiku package (results/ab1-*.txt). Note: on a fresh boot, single-thread stat()
of a private file is ~310k/s on stock and built kernels alike, ~900k/s after hours of uptime
(not investigated yet); compare only rows from the same results file.

## Root cause behind most collapses: kernel mutexes block at once and hand off

`_mutex_lock()` (locks/lock.cpp) never spins: a contended locker blocks at once, and
`_mutex_unlock()` hands ownership straight to the first waiter, which still has to be woken
and scheduled. The unlocking thread, which usually wants the lock again a microsecond later,
then queues behind it and blocks too (lock convoy). Under contention every acquisition costs a
block + wakeup, so a contended lock tops out at ~100-350k acquisitions/s system-wide, however
short its critical section. This is why so many unrelated operations plateau at the same
~110-180k ops/s total with 2-8 workers. rw_lock writers behave the same.
Linux (mutex optimistic spinning, mutex handoff only after starvation), FreeBSD and Solaris
(adaptive mutexes: spin while the owner runs) avoid this. Haiku upstream: same code.
EXPERIMENT (not a PR): exp-mutex-spin = spin up to 400 cpu_pause() before blocking; results below.

## Findings (stock 2027-18, total ops/s, 1 worker -> 8 workers)

| # | Operation | threads | processes | Lock | Status |
|---|---|---|---|---|---|
| F1 | stat() own file / shared path | 906k -> 179k / 740k -> 159k | 906k -> 183k / 743k -> 166k | vnode lock taken on every put (dec_vnode_ref_count) | fix: vfs-put-vnode-lockless |
| F2 | pread() 4 KiB, own cached file | 1.73M -> 341k | 1.75M -> 348k | sLowResourceLock in low_resource_state(), twice per file cache read | fix: low-resource-state-lockless |
| F3 | pread() same file from all workers | 1.86M -> 179k | 1.86M -> 179k | the file's VMCache lock + page busy flag (readers mark pages busy for the copy, other readers sleep) | open |
| F4 | open/close, dup/close (one team) | 1.87M -> 102k (dup) | scales | io_context::lock (rw_lock) write-locked by every fd insert/remove | open (rw_lock convoy) |
| F5 | mmap/munmap, create/delete_area | 432k -> 117k | 451k -> 160k | global sCacheListLock write-locked in every VMCache::Delete() (also in release builds), address space lock | open |
| F6 | create_port/delete_port | 739k -> 121k | 745k -> 124k | sPortsLock write | open (convoy) |
| F7 | socket()/close() UDP / TCP | 419k -> 112k / 386k -> 66k | 393k -> 117k / 360k -> 36k | sSocketLock, sChainLock, TCP: 4x cancel_timer + 4x wait_for_timer on sTimerLock | open |
| F8 | TCP timers | - | - | all TCP timers of all connections on one unsorted list (stack/utility.cpp), scanned fully on every timer-thread wakeup and rescanned from the head after every fired timer; TIME_WAIT keeps a timer 120 s per closed connection | open, bench/tcpchurn.c |
| F9 | new fd | - | - | insert_fd() scans the table linearly from slot 0 under the write lock: O(open fds) per open/socket/dup | open, bench/fdscan.c (default RLIMIT_NOFILE 256 hides it) |
| F10 | readdir /boot/system/lib | 27k -> 18k | 28k -> 18k | packagefs | not analysed |
| F11 | pthread cond ping-pong pairs (one team) | 143k -> 76k (N=4 already 83k) | - | user_mutex / condvar | not analysed |
| F12 | thread create+join, fork+exec | 38k -> 35k, 875 -> 1963 (28%) | - | team/thread creation (areas, VFS) | not analysed |

Scales fine: syscall entry, clock_gettime, get_thread_info, fstat, sem acquire/release,
port read/write, pipe and unix socket I/O.

## Fix A/B (laptop, 8 workers, total ops/s; results/ab1-stock-main-vnode-lowres-both.txt)

| Test | mode | main | vnode | lowres | both |
|---|---|---|---|---|---|
| stat own file | threads | 162k | 825k | 152k | 844k |
| stat own file | procs | 163k | 850k | 158k | 894k |
| stat shared path | threads | 163k | 1063k | 177k | 1061k |
| open/close | procs | 209k | 744k | 206k | 743k |
| open/close | threads | 153k | 154k | 155k | 153k (F4) |
| pread own file | threads | 355k | 352k | 6682k | 6574k |
| pread own file | procs | 359k | 347k | 6716k | 6959k |
| pread same file | threads / procs | 181k / 177k | 174k / 169k | 179k / 176k | 174k / 177k (F3) |
| syscall (control) | threads | 61.1M | 61.3M | 61.7M | 61.0M |

Single-worker rates unchanged within noise.
