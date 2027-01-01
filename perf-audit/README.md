# Performance and scaling audit (session 4b00da, started 2026-12-12)

User request 2026-12-12: "continue to search/audit for major performance and scaling
bottlenecks through the entire system. Don't duplicate previous work or merged/open PRs."

Out of scope because already covered: #1034 (malloc pools), #1110 (generic syscall lock,
Wine), #1125/#1124 (app_server compositing), net throughput series (tcp-local-throughput,
udp-*; alan-53), scheduler/SMP (smp-audit, sched-* PRs), page writer (#960 / page-writer-fair-quota),
resolver cache (#1277). Every finding below was checked against all 1234 RenkuOS/Source PRs
(open, merged, closed) on 2026-12-12 and against haiku/master: none fixes it, Haiku has the
same code.

## Where it stands (2026-12-31; newer than the tables and notes below)

- Merged: F1 #1311, F2 #1312, F8 #1966, F9 #1403, F14 #1313, F18 #1464, F23 #1366, F24 #1370, F27 (cause of F26) #1465.
- Merged by others: F18a #1034 (malloc pools), F16 #2359 (loopback delivered in the sending thread; not remeasured here).
- Partly: F4, poll()/select() no longer write-lock the descriptor table (#2013); open/close of one team still share the lock.
- Open PRs: #2055 (draft, kernel mutexes spin while the holder runs: the root cause below), #2180 (slab, per-CPU).
- Next: port of air/OS's VM scaling work (F19, probably part of F5/F12/F17); F25 again, now that #978, #1105 and
  #1274 are merged; then F13, F3, F11.
- No fix yet: F6, F7, F20, F22, and the registrar's timer cost per message (F24).
- Dropped or parked: F10 (low impact), F15 (not reproduced), F21 slot leak (#1345 closed unmerged), F25 priority floor
  (starves niced threads), block cache dirty walk (measured, not worth a change).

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
| F8 | TCP timers | - | - | all TCP timers of all connections on one unsorted list (stack/utility.cpp), scanned fully on every timer-thread wakeup and rescanned from the head after every fired timer; TIME_WAIT keeps a timer 120 s per closed connection | fix: #1966 MERGED 2026-12-24 (port of the air/OS timer heap), bench/tcpchurn.c |
| F9 | new fd | - | - | insert_fd() scans the table linearly from slot 0 under the write lock: O(open fds) per open/socket/dup | fix: #1403 (8000 held: 190k -> 831k open/close/s) |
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

## Experiment: spin before blocking on a mutex (exp-mutex-spin, NOT a PR)

`_mutex_lock()` spins up to 400 `cpu_pause()` (~20 us) while the lock is held before
queueing. Laptop, total ops/s, main -> spin (results/ab3-main-spin-all.txt):

| Test | mode | N=2 | N=4 | N=8 |
|---|---|---|---|---|
| pread own file | threads | 339k -> 2312k | 339k -> 1420k | 339k -> 274k |
| pread same file | threads | 158k -> 1366k | 157k -> 188k | 170k -> 138k |
| stat own file | threads | 299k -> 449k | 298k -> 338k | 182k -> 310k |
| tcp socket() | threads | 111k -> 499k | 111k -> 152k | 92k -> 45k |
| udp socket() | procs | 118k -> 505k | 111k -> 689k | 115k -> 130k |
| stat own file | procs (all = vnode+lowres+spin) | 312k -> 460k | 308k -> 810k | 188k -> 906k |

Spinning removes the convoy while 2 (sometimes 4) CPUs contend, but not at 8: once a waiter
is queued, `_mutex_unlock()` still hands the lock to it, and every later locker spins
uselessly behind a sleeping owner-to-be. Fixing the convoy needs both: spinning AND no direct
handoff (wake the first waiter, let it compete; hand off only after it has waited long, as Linux
does with MUTEX_FLAG_HANDOFF). That is a change to the most central kernel primitive (KDEBUG and
non-KDEBUG paths, recursive_lock, mutex_switch_lock, rw_lock writers) and needs a long stress
campaign; not attempted overnight. The targeted fixes (vnode, lowres) give larger gains with
far less risk and stay useful with any lock change.

## Network findings (laptop, stock modules)

- F13 TCP ephemeral ports are global: `EndpointManager::_BindToEphemeral()` takes a port only if
  no endpoint at all uses it (any local or remote address), scanning linearly under the manager
  lock. With TIME_WAIT = 2*MSL = 120 s (`TCP_MAX_SEGMENT_LIFETIME` 60 s; Linux uses 60 s total),
  at most ~64k outgoing connections can exist, i.e. ~530 new connections/s sustained system-wide.
  bench/tcpchurn.c: 64510 connections in the first 10 s, then every connect() fails with
  EADDRINUSE for the rest of the run. RFC 6056 (port selection) allows reusing a port for a
  different 4-tuple; Linux checks 4-tuple uniqueness (__inet_hash_connect) and can reuse TIME_WAIT
  ports for outgoing connections (tcp_tw_reuse, RFC 6191 with timestamps).
- F8 measured: with those 64510 TIME_WAIT endpoints on the timer list, a 1-byte ping-pong on an
  unrelated established loopback connection has p50 62-117 us but p99 9-15 ms and max 16-24 ms
  (every 10 s window, all three kernels). Baseline without TIME_WAIT endpoints: to be measured
  (paced run, tcpchurn's 4th argument).
- F14 UDP datagram reader misses its wakeup (FIXED: datagram-lost-wakeup, #1313, tested laptop + x86_64 + 32-bit):
  `DatagramSocket::_Wait()` (headers/private/net/ProtocolUtilities.h; UDP, raw IPv4/IPv6 and link
  sockets) unlocks fLock and then blocks on fNotify, while `_NotifyOneReader()` releases fNotify with
  B_RELEASE_IF_WAITING_ONLY. A datagram queued between the unlock and the block wakes nobody: the
  reader sleeps with it queued, until its timeout or the next datagram (forever with neither). The
  stack's own fifo (stack/utility.cpp) avoids this with a waiter count; DatagramSocket never had one
  (unchanged since Haiku 2010). netstat's Recv-Q was no evidence: net_socket.cpp always reports 0.
  bench/udploss.c on stock VM 108 (results/udploss-vm108-stock.txt): with ONE thread, 29 receives
  timed out in 30 s and 28 of those datagrams turned up later, i.e. were queued all along; 8 threads:
  213 timeouts, 205 late. Every loopback request/response over UDP (local DNS resolver, IPC over UDP)
  can stall for its full timeout. `WakeAll()` (UDP close) has the same window with B_RELEASE_ALL:
  bench/closewake.c saw a recv() not woken by close() once in 3000 rounds on stock.
- F15 thread creation: `scal thread` (pthread_create + join) reported failures at 4-8 workers on the
  laptop in every kernel. "(No error)" was a bench artifact (pthread_create returns its code, errno
  untouched). bench/thrchurn.c prints the code and system used_threads: on VM 108 (2 vCPUs, stock)
  1/2/8 workers x 8 s, 149k/134k/88k threads created, 0 failures, used_threads flat (~185-194):
  dead threads are reaped promptly there. Not reproduced off the laptop; rerun thrchurn there.
- F4 detail: io_context::lock is an rw_lock; get_fd()/get_open_fd() take it for reading (fstat still
  scales: 5.0M -> 17.8M at 8 threads), insert_fd() (open, dup, socket) and close take it for writing
  and scan the table linearly from 0 (F9): threads of one team doing open/close or dup/close
  collapse (dup_close 1.87M -> 102k, processes scale to 10M). Linux: files_struct lookups under RCU
  without locks, allocation under file_lock with a bitmap (find_next_fd). Architectural; not attempted.
- F16 loopback delivery is serialized: every locally routed packet (datalink.cpp, RTF_LOCAL) is queued
  to the interface's receive_queue and handled by its single `device_consumer_thread`, so all loopback
  traffic of the system (TCP and UDP) is processed on one thread, with a context switch per packet.
  Linux delivers loopback on the sending CPU (netif_rx -> per-CPU backlog, processed in that CPU's
  softirq). Architectural; not attempted.
- Policy module (network/policy, Dec 2026): no cost on loopback or without a decider (checked before
  its lock); with a decider, every UDP datagram to a remote peer takes the global policy mutex. Note
  only, no measurement.
- F17 area create/delete (mmap/munmap, create_area/delete_area) collapse across processes too
  (mmap 454k -> 158k, area 490k -> 95k at 8 processes): each pair takes several global write locks:
  `VMAreas::sLock` (area id tree, Insert and Remove), `sCacheListLock` (VMCache::Delete takes it for
  writing even without DEBUG_CACHE_LIST, as the sync point for vm_cache_acquire_locked_page_cache()),
  `sAvailableMemoryLock` (reserve/unreserve), plus sAreaCacheLock on cache merges. Each is held
  briefly; the collapse is the rw_lock writer convoy (same handoff as mutexes, see the spin
  experiment). Linux has no global area tree (per-mm maple tree, per-VMA locks). Replacing the
  sCacheListLock sync point needs a grace-period scheme: not attempted.

## F8 measured: TCP timer list vs TIME_WAIT (VM 108 stock 2027-1, results/tcpchurn-vm108-stock.txt)

bench/tcpchurn.c paced at 400 loopback connections/s (each leaves a TIME_WAIT endpoint with a
120 s timer), RTT of a 1-byte ping-pong on a separate established connection:

| time | TIME_WAIT endpoints | conn/s | RTT p50 | RTT p99 |
|---|---|---|---|---|
| no churn | ~0 | 1 | 60 us | 0.11-0.14 ms |
| 20 s | 7.8k | 391 | 62 us | 0.22 ms |
| 60 s | 23k | 388 | 39 us | 1.3 ms |
| 120 s | 46k | 382 | 40 us | 3.7 ms |
| 140 s (first TIME_WAITs expire) | ~47k | 124 | 7.3 ms | 27 ms |
| 180 s | ~47k | 258 | 3.2 ms | 15 ms |

Cause (stack/utility.cpp): sTimers is an unsorted list under the global mutex sTimerLock.
- timer_thread() scans the whole list on every wakeup to find the next due time, and restarts the
  scan from the head after each timer it runs.
- set_timer() wakes the thread whenever the new timer is due before the current earliest one: with
  thousands of TIME_WAIT timers that is nearly every short TCP timer (retransmit, delayed ACK), i.e.
  nearly every segment. Each wakeup = an O(N) scan holding sTimerLock, while every set_timer() and
  cancel_timer() of every connection waits for it.
- Once the TIME_WAIT timers start expiring (400/s), that is 400 full scans/s of ~47k entries: median
  RTT x100, connection rate / 3.

Fix direction (not attempted; design decision): an ordered structure. A list kept sorted by due is
not enough (a 200 ms retransmit timer would walk back past 47k later TIME_WAIT entries on each
insert). Needs a heap or hashed timer wheel (Linux: timer wheel, TIME_WAIT via inet_twsk_schedule on
the wheel; FreeBSD: callout wheel), which needs a slot/index per timer: struct net_timer is shared by
all net modules (headers/private/net/net_stack.h), so changing it means rebuilding all of them
together (they ship in one package, so feasible). Combined with F13 (TIME_WAIT 2 x 60 s and global
ephemeral ports), busy TCP servers/clients on RenkuOS degrade after ~2 minutes of sustained churn.

## Patches (2026-12-13)

| Patch | Finding | State | Evidence |
|---|---|---|---|
| vfs-put-vnode-lockless | F1 | submitted #1311 | laptop A/B; VFS stress x86_64 + 32-bit |
| low-resource-state-lockless | F2 | submitted #1312 | laptop A/B; VFS stress x86_64 + 32-bit |
| datagram-lost-wakeup | F14 | submitted #1313 | udploss/closewake laptop + x86_64 + 32-bit |

Submitted 2026-12-13 as #1311/#1312/#1313 (folders in ../submitted/). Prefilled PR links: PR-LINKS-perf.md. Not patched (analysis + measurements only): F3-F9, F13, F15-F17.

## Round 2 (2026-12-13): malloc, user mutexes, soft faults (laptop stock 2027-18, results/laptop-malloc-fault-mutex-stock.txt)

Prompted by idumych's renku-work page ("Measuring multi-core scaling": small malloc/free 500x slower at
8 threads in QEMU, blamed on one shared page lock; status "investigating", no PR).

- F18 contended user mutexes convoy. bench/mutexcont.c: N threads, one pthread mutex, tiny critical
  section: 1 thread 44.6M lock/unlock/s; 2 threads 292k/s total (150x less), 4: 1.04M, 8: 6.8M.
  Cause: pthread_mutex_lock() and libroot's mutex_lock() call _kern_mutex_lock() on the first failure
  (no spinning; libroot's MUTEX_FLAG_ADAPTIVE loop only retries while WAITING is set, and the malloc
  mutexes don't set it), and user_mutex_unblock() hands the mutex to the sleeping waiter ("not merely an
  unblock, but a hand-off"): the unlocking thread cannot retake it and must sleep, so every acquisition
  costs a context switch. Linux futex/glibc: unlock releases, the waker can barge; FreeBSD libthr spins
  _thr_spinloops (2000) on SMP before sleeping. No RenkuOS PR (#1038 is a sem race fix); Haiku same code.
- F18a malloc: bench/mallocscal.c (each thread same work, 64-slot working set, blocks touched):
  16-256 B: 1/2/4/8 threads = 0.04/0.12/0.20/5.4 s (147x at 8). 8 threads > 7 usable pools, so two
  threads share a pool mutex -> F18 convoy. 2 threads 3.3x = false sharing of the packed pool mutexes and
  dir_infos. Both are what open #1034 (DruSatori, 16 pools + cache-line padding) addresses; F18 remains
  for any shared pool. MALLOC_OPTIONS=+ has no effect on stock (#1034 adds it).
- F20 PagesAllocator (libroot malloc's page source, one per process): fLock is held across
  resize_area() (grow and shrink of the heap area) and munmap() of chunks cut from it (TODOs in the code:
  "We could use an inner lock here to avoid contention"); those syscalls take the global VM locks (F17).
  FreePages() trims to 25% of used (min 512 KiB) under the lock. malloc_mmap() memsets every reused
  chunk ("!cleared"): 128 KiB-1 MiB blocks cost ~39 us per malloc/free on ONE thread (15.6 s for 400k),
  8 threads 4x that. OpenBSD's map() only needs zeroed pages for calloc/fresh-cache paths.
- F19 soft page faults serialize per team. bench/faultonly.c (each thread its own 128 MiB area, untimed
  create; timed: touch every page): threads 1/2/4/8 = 658k/162k/161k/170k faults/s TOTAL (2 threads 4x
  slower than 1); processes 545k/804k/850k/954k. Per-team in the fault path: the address space read lock
  and the translation map's recursive_lock (X86VMTranslationMap::Lock, a kernel mutex -> hand-off convoy,
  same root as the kernel mutex section). Map() queues no TLB invalidation, so no ICIs. The kernel spin
  experiment helped fault16 at N=2 only (9.3k -> 25.6k), like the other convoys.

### Experiment: spin-then-block for user mutexes (exp-user-mutex-spin, NOT a PR; bench/exp-user-mutex-spin.patch)
libroot only: pthread_mutex_lock() and libroot mutex_lock() spin (pause) up to MUTEX_SPINS iterations
while the mutex is held and nobody sleeps on it yet, then fall back to the kernel. Tested via
LIBRARY_PATH on the laptop, no install (results/laptop-libroot-mutex-spin-ab.txt). 8 threads:
mallocscal small 5.5 s -> 0.33 s (200 spins) / 0.31 s (1000); 4-64 KiB 5.3 s -> 0.35 / 0.30 s.
mutexcont 2 threads 299k -> 16.1M/s; 4: 3.4M -> 3.5M (200) / 7.6M (1000); 8: 2.7M -> 3.0M / 6.3M.
Uncontended mutex and pair_cond unchanged. Once a thread sleeps, the kernel hands the mutex to it
(user_mutex_unblock), so with 4-8 contenders the convoy comes back: the rest needs the kernel hand-off
changed (or a barging unblock), a design decision. First build read MUTEX_SPINS with getenv() in the
lock path and deadlocked mallocscal; the second reads it once in a libroot constructor.

- F21 BMessage synchronous sends: only 3 cached reply ports per team (Message.h sNumReplyPorts = 3).
  A 4th concurrent synchronous sender does create_port() + delete_port() per message (global sPortsLock,
  F6) plus set_port_owner(). bench/msgscal.cpp (N client threads, each SendMessage()+reply to its own
  BLooper; results/laptop-msgscal.txt): threads 1/2/4/8 pairs = 76k/137k/65k/53k round trips/s total;
  processes 76k/145k/224k/323k. With the spin libroot: threads 76k/139k/132k/85k. Haiku: same 3 ports.
  Fix idea: a per-thread cached reply port (TLS), keeping the static arrays for ABI. No RenkuOS PR.
- F22 every local BMessenger::SendMessage() takes gDefaultTokens' single pthread mutex
  (BTokenSpace::AcquireHandlerTarget, TokenSpace.cpp) and allocates a BMessage copy (malloc, F18a),
  then the target looper's queue lock: per-team serialization for messaging-heavy apps.
- F10 analysed: packagefs_read_dir() takes the directory's WRITE lock (DirectoryWriteLocker) because
  directory cookies are iterators registered with the directory; readers of one directory serialize.
  Low impact. #419 (rainygirl, open) touches the same file for read()-vs-activation locking.
- Block cache checked: block_cache_get/put take cache->lock as a reader; transactions write. Not a
  per-read bottleneck; BFS metadata ops are limited by the BFS volume/journal first (create_unlink flat).

### F21 detail: BMessage reply port slot leak (results/laptop-replyleak.txt)

Each synchronous `SendMessage()` whose reply times out (or whose target goes away) replaces its cached reply port but never frees the slot (`Message.cpp`, since 2005, same in Haiku). After 3 such sends every synchronous send in the team creates and deletes a port of its own. `bench/replyleak.cpp` lists the team's ports during a slow send: stock uses a one-off `tmp_reply_port` after 4 timeouts; fixed builds keep using a cached port (x86_64 and 32-bit). Branch `bmessage-reply-slot-leak` (fix only; PR #1345 closed 2026-12-14, superseded by #962 which fixed the same block); `bmessage-reply-port-cache` (3 -> 16 ports) was measured and dropped: no gain at 8 thread pairs (results/laptop-msgscal-reply-cache.txt). The in-team collapse at 4+ pairs is user mutex convoys (spin experiment doubles it), not reply ports.

### F23: signals serialize on the team mutex (results/vm109-sigscal-stock.txt)

`handle_signals()` takes the team's kernel mutex (`TeamLocker`) for every signal it delivers, and `sigaction()` for every call, only to read or write `fSignalActions`. Threads of one team convoy on it; separate processes scale (VM 109, 2 vCPUs, total ops/s):

| | 1 | 2 threads | 2 processes |
|---|---|---|---|
| pthread_kill(self) + handler | 901k | 79k | 1.63M |
| sigaction read+write | 4.28M | 139k | 8.32M |
| sigprocmask block/unblock | 2.78M | 4.22M | 5.43M |

Matters for runtimes that signal their own threads (Go's async preemption with SIGURG, JVM safepoints, SIGPROF profilers, timers with SIGEV_SIGNAL). The locking of `fSignalActions` was also inconsistent: the forced-signal and bad-signal-stack paths wrote it under `team_lock`, not the team mutex. Prototype `signal-actions-signal-lock`: `signal_lock` protects the actions for every reader and writer; the team mutex is only taken where the thread list or exit/exec state needs it. Test on VM 109 running.

### F11 analysis: pthread_cond wakeups block twice (design item, no patch)

`cond_signal()` releases `cond->lock` and `_kern_mutex_unblock()` hands it to one waiter; the woken thread then calls `pthread_mutex_lock()` on the mutex the signaller usually still holds, and blocks in the kernel a second time (`pthread_cond.cpp` `cond_wait()`). A broadcast wakes every waiter only to queue them on that mutex. With the kernel's hand-off user mutexes (see the spin experiment) each wakeup is two kernel block/unblock round trips, which is why pair_cond collapses at 4+ threads and spinning does not help. Linux once requeued waiters onto the mutex (`FUTEX_CMP_REQUEUE`); glibc's current condvar dropped that. Changing it belongs with the user-mutex design decision (hand-off vs barging), not a small patch.

### Page allocate/free path (2026-12-13, results/vm109-pagechurn-faultonly-stock.txt)
Code: each page allocation takes sFreePageQueuesLock (rw_lock, read) plus the free queue's and the target
queue's spinlocks; each free takes the source queue spinlock, the free queue spinlock and
sFreePageCondition's spinlock (NotifyAll on every free; the only waiter is the page scrubber). All global,
no per-CPU page cache (Linux per-CPU pagesets, FreeBSD per-domain/per-CPU UMA page caches).
bench/pagechurn.c (loop: mmap anon, touch every page, munmap) on VM 109 (2 vCPUs): processes 1/2 =
531k/769k pages/s (1.45x on 2 CPUs; 4 and 8 procs flat at ~0.75-0.8M): no collapse at 2 CPUs.
Threads of one team collapse 479k -> 35k at 2 threads, independent of the mapping size (1-64 MiB), and
faultonly (no mmap/munmap in the loop) shows the same 595k -> 39k: this is F19 (per-team fault locks),
15x on this VM against 4x on the laptop; mmap/munmap add nothing measurable on top.
Open: the global allocator can only be judged on more CPUs (laptop faultonly processes 545k -> 954k at 8
= 1.75x is a hint); run pagechurn procs 1-8 on the laptop when it is free.

### F24: registrar message delivery throttles to 2000 msgs/s per target after a burst (results/vm108-regscal-stock.txt)
Every BMessageRunner message in the system is sent by the registrar's one `timer_thread` (EventQueue) through
MessageDeliverer. MessageDeliverer::DeliverMessage() writes to the target port only while that port has no
queued backlog; once a burst fills the port (B_LOOPER_PORT_DEFAULT_CAPACITY = 200), every later message to it is
queued, and the deliverer thread retries only every kRetryDelay = 100 ms. From then on the target receives at most
200 messages per 100 ms = 2000/s, and runner messages (timeout = interval) are dropped. bench/regscal.cpp, VM 108:
runners 150 x 5 ms = 30k msgs/s delivered 100%; 190 x 10 ms 100%; 250 x 10 ms 81%; 300 x 10 ms 56%; 1000 x 10 ms
2% (2084/s); 100 x 1 ms 2% (2091/s). The rate is not the limit, the burst size is. Realistic trigger: a looper that
stalls briefly (its port fills with app_server and other messages too), after which registrar messages to it
(runners, roster watching/broadcasts) lag up to 100 ms until the backlog clears. Fix idea (small, registrar only):
in DeliverMessage(), flush the target's backlog first (send queued messages until B_WOULD_BLOCK) before deciding
whether to queue the new one, so delivery resumes as soon as the receiver has caught up; possibly a shorter retry
delay. Also: _DoEvent() does BList::IndexOf over all runners and EventQueue memmoves the event list per firing
(O(runners) per message; 7% + 18% of the timer thread at 1000 runners) - minor.
Fixed: PR #1370 (registrar-deliver-backlog, flush first): 300 x 10 ms 10% -> 80% (x86_64), 11% -> 70% (32-bit); results/vm10[89]-registrar-deliver-ab.txt. Timer-thread cost per message (IndexOf/memmove) still open, see TODO.
Roster requests (GetAppList + GetRunningAppInfo round trips, one registrar looper thread): procs 1/2/4/8 = 24.9k/
43.7k/47.2k/59.1k req/s on 2 vCPUs; threads 23.7k/43.6k/57.7k/39.0k - no collapse; not a bottleneck at this scale.

### F25: two nice-19 CPU hogs make every program start 15x slower (results/vm108-exec-starved-by-nice19.txt)
VM 108 (2 vCPUs, low latency mode), two `nice -n 19` busy loops (priority 1): a shell starting /bin/true or an
empty program goes from 4.4-4.7 ms to 68-71 ms each; scal -p fork_exec 736/s -> 13/s; fork alone 3162 -> 707/s.
Pipe ping-pong is not hurt (126k round trips/s), so plain wakeups do preempt the hogs. forklat: with the hogs,
fork -> child running 1.3 ms, child done -> reaped 10 us, but exec + run of /bin/true ~80 ms: the exec'ing
process itself loses the CPU to the priority-1 hogs.
Cause (source): a thread that uses up its quanta is penalised down to _GetMinimalPriority() = priority/5 (2 for
normal threads), and _ComputeEffectivePriority() then subtracts fAdditionalPenalty % effective with no floor,
so it reaches 1, the hogs' priority; ties run round robin with the hogs' 4.7 ms quanta. New threads and
teams inherit their creator's fPriorityPenalty and fAdditionalPenalty (ThreadData::Init()), so a forked
child starts penalised; exec is ~4 ms of CPU with few sleeps, so CancelPenalty() rarely runs.
Related open PRs: #1274 (own: clear fAdditionalPenalty in CancelPenalty), #1105 (atomozero, opt-in
scheduler_sleeper_penalty), #978 (idumych, burst-based penalty). Next: measure this case with #1274 (and the
#1105 setting) before proposing anything; a candidate small fix is to clamp the effective priority at
_GetMinimalPriority() after the additional penalty, so normal threads stay above nice-19 hogs.
Fork scaling itself (F12): with idle CPUs, scal -p fork N=1 3466/s, N=2 1882-1914/s total; profile -a: 75%
idle, so the forkers mostly wait (VM HLT wakeups); laptop measurement still needed.
F25 measured (results/vm108-f25-sched-kernels.txt), two nice-19 hogs on 2 vCPUs, stock / #1274 / floor:
program start (shell loop) 99 / 85-102 / 1.7 ms; fork+exec 80 / 89 / 1.0 ms; fork 1.5 / 1.5 / 0.25 ms.
#1274 does not help here (exec'ing threads rarely sleep long enough to cancel the penalty). The floor fixes it,
but changes CPU sharing: 2 normal + 2 nice-19 busy loops, stock gives the nice ones 35% of the CPU (nice
barely works), floor gives them nothing while the normal ones run (strict priority). Starving priority-1
threads also starves the page scrubber (priority 1), and a niced thread holding a lock that normal threads
need would stall them (no priority inheritance for mutexes). Decided: record only, not submitted (branch
sched-penalty-floor kept locally); recheck when #978 or #1105 merges.

### F19 corrected, F12, F15 on the 8-CPU laptop (results/laptop-faults-fork-threads.txt)
- F19: page faults of threads of ONE team collapse (faultonly 1 thread 613k/s, 2-8 threads ~165k/s total,
  less than one thread), processes scale (1.45M/s at 8). So it is not the page allocator but the per-address-
  space page table lock: X86VMTranslationMap::Lock() (a recursive_lock, i.e. a sleeping mutex) is held over
  each map_page(); 66% of vm_soft_fault time is waiting for it, CPUs 91% idle. Hits multi-threaded programs
  that touch fresh memory (allocators, JITs, WebKit, compilers with threads). Fix needs finer page-table
  locking (Linux: split PTE/PMD spinlocks per page-table page) or a lock that does not sleep for such short
  holds: design work, no patch. No RenkuOS PR touches the translation map lock (searched 2026-12-13).
- F12: fork peaks at 2 processes (5.35k/s) and drops to 4.3k/s at 8; fork_exec peaks at 4 (2.0k/s). Profile:
  write waits on global VM rw_locks (sCacheListLock in VMCache::Init/Delete, sAreaCacheLock, area hash) =
  F5's locks. Part of it is debug cost: x86 nightlies build with KDEBUG_LEVEL 2 (arm64 uses 1, #572), which
  enables DEBUG_CACHE_LIST, a global list of every VMCache written under sCacheListLock on each creation.
  VMCache::Delete takes it for writing in every build (sync point for vm_cache_acquire_locked_page_cache()).
- F15 (thread creation failures on the laptop): not reproduced, 0 failures at 1/4/8 workers; closed.

### F26 (started): app_server with many clients (bench/appscal.cpp; laptop 8 CPUs, stock 4512a6e2, 2026-12-13)
N processes, each its own window, op + Sync(), total ops/s at 1/2/4/8 processes:
text (DrawString 20 chars): 82k / 148k / 218k / 108k (121k rerun); bitmap (DrawBitmap 64x64): 50k / 90k / 170k / 62k;
fill (16 FillRect): 9.7k / 18k / 22k / 46k (windows overlap, clipping varies: unreliable).
"frame" mode is invalid (BWindow::Frame() is answered from a client cache: 6M/s): replace with a real round trip.
Drawing scales to 4 clients and halves at 8 (16 busy threads on 8 CPUs, but a halving suggests a convoy).
Profiling it with profile -a -k -f -S hung the profiler; kill -9 of it took the laptop down (KDL?). Next: profile on
VM 108 with -s 8 and a short run.
F26 VM 108 (results/vm108-appscal.txt; frame mode now BScreen(w).Frame(), a real round trip): frame 16k/57k/45k/39k,
text 20k/56k/51k/42k, bitmap 14k/45k/38k/27k at 1/2/4/8 clients (peak at 2 = CPU count: each client has a server
thread). Profile with 4 text clients: idle 32%, GlyphLayoutEngine::LayoutGlyphs 11.6%, ConditionVariable wait/notify
17% (port message hand-offs), HWInterface::CopyBackToFront 0.12%: no lock convoy on the VM.
Suspect for the laptop's halving at 8 clients, not confirmed: every screen update copies back buffer -> front
(video memory) while holding HWInterface::fFloatingOverlaysLock, one global BLocker for the cursor
(CopyBackToFront(), HWInterface.cpp); the back buffer is always used (AccelerantHWInterface::_UpdateBackBuffer)
and the compositor (off by default) presents through the same lock. On the VM the front buffer is ordinary
memory, so the copy is cheap there. Next: profile on the laptop (8 CPUs, real VRAM) with -s 8, SIGINT only.
F26 laptop (results/laptop-appscal.txt): all modes peak at 4 clients and fall to ~40% of that at 8: frame
54k/104k/182k/143k/69k, text 98k/188k/325k/274k/123k, bitmap 53k/99k/169k/135k/61k at 1/2/4/6/8. Profile at 8 text
clients: 71% idle (cstates_idle), thread_block 8.6%, ConditionVariable wait/notify 8%; no drawing code and no
CopyBackToFront in the top 70. The CopyBackToFront/fFloatingOverlaysLock suspect is ruled out: frame mode (one
round trip, no drawing) collapses as much as drawing, and the CPUs sit idle. The loss is in waking threads once
clients + server threads (2 per client) exceed the CPU count. Next: same pattern without app_server (portpong.c,
pingpong.c pairs) to see whether it is the scheduler.
F26 control (results/laptop-ipc-pairs.txt): the same round-trip pattern without app_server scales to 8 pairs:
ports 132k/246k/474k/525k/649k, pipes 135k/262k/493k/679k/781k round trips/s at 1/2/4/6/8 pairs. Kernel ports and
the scheduler are not the limit; the collapse past 4 clients is inside app_server (a lock that sleeps, as the
CPUs are idle).

## F27 libroot rw_lock: readers serialize on its internal mutex (app_server, libbe)
Cause of the F26 collapse. libroot's userland rw_lock (MultiLocker in app_server: Desktop fWindowLock and
fScreenLock, taken on every request; also libbe's LooperList, FontCache) takes its internal mutex on every read lock
and unlock. That mutex is not adaptive (flags 0: one try, then _kern_mutex_lock), and once one thread waits the
WAITING bit makes every later locker go through the kernel's hand-off queue: a convoy. rwbench
(results/laptop-rwbench-stock.txt), 1 us of work between lock calls, ops/s at 1/2/4/8 threads: no lock
0.96M/1.80M/3.38M/6.67M, atomic counter 0.99M/1.75M/3.25M/6.25M, rw_lock read 1.00M/1.05M/0.15M/0.41M,
pthread_rwlock read 0.96M/0.87M/0.15M/0.39M (same design). With 200 ns: rw_lock 4.1M at 1 thread, 0.15M at 2.
No RenkuOS PR touches libroot rw_lock (searched rw_lock, MultiLocker, rwlock, locks.h).
Fixed: MERGED #1465 (branch libroot-rwlock-reader-fast-path): port the kernel rw_lock counting (one atomic add for a
reader that meets no writer; writers and readers that meet one use the mutex and queue). Struct size unchanged,
holder kept. pthread_rwlock has the same problem: separate item, after this.

### F19 with #2055 (G6 VM, 4 vCPUs, 2027-01-01, results/g6vm-faults-2055.txt)
`faultonly 4 128`, median of 5 runs, page faults per second in total:

| | stock 4859, level 2 | level 1 without #2055 | level 1 with #2055 |
|---|---|---|---|
| 1 thread | 320,545 | 286,968 | 431,703 |
| 2 threads | 3,268 | 3,865 | 395,902 |
| 4 threads | 3,478 | 3,459 | 472,141 |
| 1 process | 218,688 | 250,021 | 254,756 |
| 2 processes | 48,037 | 42,972 | 413,057 |
| 4 processes | 19,720 | 18,973 | 545,610 |

- The collapse is not caused by the debug level. It goes away with #2055.
- With #2055, 1 to 4 threads still hardly scale. That is what the VM port (port-vm-scalable) is for.
- #2055 leaves the mutex of level 2 kernels (the x86 nightlies) alone: branch mutex-spin-kdebug.
- Limits: the samples vary a lot (4 threads with #2055: 143,000 to 601,000), the two level 1 builds have different base
  commits (d3639d9006, a9d43d758f), and waking a thread is very slow in this nested VM. On the laptop, without #2055, the
  loss was 613,000 to about 165,000. Don't quote the factor as a hardware number.
