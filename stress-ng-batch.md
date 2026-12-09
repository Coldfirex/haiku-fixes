# stress-ng batch

User decision 2026-12-07: run every remaining stress-ng test first, then send all PRs from stress-ng (and bugs found while
running it) together. Each fix has a folder here (format-patch on RenkuOS main, STATUS, README). Nothing is pushed or
opened until the user approves the whole set.

## Fixes (all rebased on main 3e5fc810b, 2026-12-07)

| Folder | Found by | Tested |
|---|---|---|
| tcp-send-autosize | netperf / bulk TCP (Haiku #15886) | laptop + VMs |
| unix-stream-full-send | sockpair | sockpair passes; stock 2027 still fails (lap-2027, vm109-2027) |
| udp-sendto-any | udp | udp passes; stock 2027 still fails |
| libroot-abort-reraise | sigabrt | abort_signal_test; sigabrt passes |
| pty-open-not-session-leader (2 commits) | pty | pty_open_test; pty passes |
| tty-tcdrain-break (2 commits) | pty | tty_termios_test |
| kernel-bitmap-highest-set | madvise/mlock panic | VM 108 runs, BitmapTest |
| kernel-vm-unmap-writeback | msyncmany/mmapmany hang | msm 32768: 107 s -> 0.13 s; durability 3/3 |
| kernel-file-cache-gap-race | mmaptorture InsertPage panic | gaprace: stock 3/3 panic, fixed 4/4 clean |
| kernel-fork-tls-user-memcpy | resources (OOM) panic | stock 3/4 panic, fixed 0/28 |
| kernel-vfs-publish-vnode-cleanup | resources (OOM) pipe() panic | 0/28 with the fix |
| kernel-mlock-no-file-wiring | mmaptorture WiredCount ASSERT | stock: mlockrace 3/3 panic; fixed: mlockrace 0/4, mmaptorture 12/12 |
| libroot-brk-foreign-area | brk (32-bit) | brkcheck: stock 1/3 data loss, fixed 0/3 (ENOMEM); stress-ng run pending |
| kernel-cpu-timer-disarmed | syscall: SIGPROF from getitimer 1 us | laptop: syscall stock 0/3, fixed 3/3; itimer.c clean |
| headers-x86-fenv-mxcsr | sigfpe (32-bit): stack smash | fenvclear.c stock aborts, fixed clean; stress-ng rebuild testing |
| kernel-vm-reserve-pages-wakeup | bigheap: reserve_pages ASSERT panic | stale mutex wake-up found with a debug kernel; fixed kernel testing |
| vfs-chroot-not-directory | chroot (F) | compiles; final gate |

## Testing still to do
- [ ] VM 108: categories A-G on stock 2027 (rerun on the new base)
- [ ] VM 108: category F on stock 2027 (in a snapshot). VM 109 done: same 4 failures as old base (close, rlimit, chroot, syscall)
- [x] laptop: C 19/0, D 28/0 (msyncmany hang only), no panics
- [x] WiredCount ASSERT: pre-existing (stock+85c27c4f6 2 of 9); cause found, reproduced (mlockrace 3/3), fix kernel-mlock-no-file-wiring
- [ ] Final gate: one build with ALL fixes on the current base, every category on VM 108, VM 109 and the laptop (A-C, G),
      plus the crash stressors that stock skips (madvise mlock mlockmany mmaptorture filerace)

## Open failures (no fix yet)
- reserve_pages ASSERT waiter.requested == waiter.reserved (mmapmany; pre-existing on stock 2027)
- (fixed: kernel-mlock-no-file-wiring) WiredCount ASSERT: mlock() wires file pages before failing EINVAL; test queued
- msyncmany hang (VM 109 stock 2027), mmapmany hang (VM 108)
- sigfpe (32-bit): = x86 fenv.h feclearexcept() stores 32-bit MXCSR into a short, fixed (headers-x86-fenv-mxcsr)
- bigheap SIGSEGV (VM 108); brk = fixed (libroot-brk-foreign-area)
- category F (VM 109, stock 2027): close = stress-ng bug, NOT RenkuOS: stress_close_func() has int fds[MAX_CLOSE_FDS=65536] (256 KiB) on a pthread stack; RenkuOS default USER_STACK_SIZE is 256 KiB (Linux 8 MiB, FreeBSD 2 MiB) -> stack overflow, SEGV_MAPERR in the stack area (strace -t -T on laptop). Fix belongs in stress-ng (heap array or pthread_attr_setstacksize); propose upstream with the stress-ng upgrade. rlimit (setrlimit RLIMIT_AS EINVAL: limit not supported); syscall. chroot: fixed (vfs-chroot-not-directory)
- transient ld ENOSPC on VM 108 /boot with 62 GB free (5 sightings; BFS?). 5th: 2026-12-07 ~21:10, same step (first kernel_core.o ld -r merge after recompiling signal.o + vm.o), retry OK -> reproducible enough to investigate. 4th: 2026-12-07 20:4x, "ld: final link failed: No space left on device" merging kernel_core.o (ld -r), 61.4 GiB free; the retry succeeded.
- lockbus once on VM 109 (3/3 reruns pass; watch)

## Not RenkuOS bugs / feature gaps (for the record, no PR in this batch)
- close: stress-ng stack overflow (see above); candidate stress-ng upstream patch.
- rlimit: setrlimit(RLIMIT_AS) returns EINVAL: RenkuOS has no address-space limit. POSIX.1-2017 lists RLIMIT_AS; implementing it is
  feature work (enforce in VMAddressSpace reservations), not a bug fix. Decide with the user whether to take it on.
- sigxfsz: setrlimit(RLIMIT_FSIZE) returns EINVAL: common_setrlimit() (thread.cpp) accepts only NOFILE, NOVMON and CORE 0/0;
  getrlimit reports FSIZE as RLIM_INFINITY. No file size limit, so no SIGXFSZ/EFBIG. POSIX.1-2017 write(): "an attempt to
  write at or beyond the limit ... SIGXFSZ ... [EFBIG]", partial write up to the limit. Linux/FreeBSD implement it.
  Feature: per-team limit, inherited by fork()/kept by exec(), checked in write/pwrite/writev and extending ftruncate.
  Decide with the user (together with RLIMIT_AS).
- sigsegv (x86_64): stress-ng touches non-canonical addresses (0x8000..., 0x1000...): that is a #GP, not a page fault, and
  the CPU gives no fault address. RenkuOS (arch_int.cpp x86_unexpected_exception) sends SIGILL/ILL_PRVOPC with si_addr = ip,
  which is POSIX-consistent (for SIGILL si_addr is the faulting instruction). Linux sends SIGSEGV, si_code SI_KERNEL (128),
  si_addr NULL, which stress-ng skips. stress-ng applies its data-address check to SIGILL too: stress-ng expectation, not a
  RenkuOS bug. Optional behaviour change (SIGSEGV for a #GP from a memory access, as Linux) -- ask the user.
- syscall: = getitimer() of a disarmed CPU timer returns 1 us, fixed (kernel-cpu-timer-disarmed)
- Final gate started 2026-12-07: laptop haiku 2027-3 (all 14 fixes, x86_64) categories A B C D G; VM 109 gate build (x86_gcc2)
  in progress. sigfpe/bigheap/reserve_pages still open, so the gate is re-run if more fixes land.
- pty tcflow (laptop gate A, the one A failure left: "tcflow TCOOFF on follower pty failed ... Invalid Argument"): tty.cpp
  ignores TCXONC ("even Linux doesn't handle it" -- wrong: Linux n_tty_ioctl does TCOOFF/TCOON = stop/start output,
  TCIOFF/TCION = send STOP/START char). POSIX.1-2017 tcflow(). RenkuOS tty has no output-stop state or IXON flow control:
  feature gap, decide with the user (with RLIMIT_FSIZE / RLIMIT_AS).
- laptop gate A (all fixes): PASS 17, FAIL 1 (pty tcflow), 0 panics; stock 2027 had 3 failures (sockpair, udp, pty).
- VM 108 stock 2027 rerun (sng2027c, done 17:20): A 15/3, B 20/3, C 19/0, D 26/1 (+mmapmany, msyncmany hangs), E 32/0,
  F 6/4 (close, rlimit, chroot, syscall), G 76/1 (lockbus); 0 panics. resources: children SIGSEGV (3 of 256) -- expected
  to be the fork TLS bug (kernel-fork-tls-user-memcpy); check in the gate. syscall output lost with the F rollback; the
  gate F runs keep it.
- LAPTOP GATE DONE (haiku 2027-3, all 14 fixes, nothing skipped): A 17/1 (pty tcflow gap), B 21/2 (sigsegv = stress-ng
  expectation, sigxfsz = no RLIMIT_FSIZE), C 19/0, D 32/0 (madvise mlock mlockmany mmaptorture filerace all pass, no
  msyncmany hang), G 78/0; 0 panics. Restored to stock 2027-1.
- bigheap (VM 108, 2027): parent stress-ng SIGSEGV (rc 139): stock 6/10, all-fixes 3/10 -> separate bug, not fixed by the
  batch; reproducible, investigate.
- VM 109 GATE DONE (x86_gcc2, haiku + haiku_x86 2027-3, all 14 fixes): brk 3/3 pass; A 17/1 (pty tcflow), B 21/2 (sigfpe
  open, sigxfsz gap), C 19/0, D 32/0, E 33/0, F 7/3 (close, rlimit, syscall -> kernel-cpu-timer-disarmed), G 77/0;
  0 panics (F's 304 "panic/KDL" lines are "vm_soft_fault: va not covered by area" from bad-address tests, as on stock).
  Rolled back, snapshot deleted.
- VM 108 GATE DONE (x86_64, haiku-gate 2027-3, 14 fixes, no timer fix): A 17/1 (pty tcflow), B 21/2 (sigsegv, sigxfsz),
  C 19/0, D 32/0, E 33/0, F 7/3 (close, rlimit, syscall = timer fix not in this package), G 76/1 (lockbus, fails on stock
  too, VM only); VM stayed up, no panic (the "34 panic/KDL lines" in D is stress-ng's counter, which includes the benign
  "vm_soft_fault ... not covered by area" messages). bigheap x10: stock 7/10 SIGSEGV, gate 3/10 -> bigheap still open.
  Rolled back, snapshot deleted.
- sigfpe (32-bit): FIXED, headers-x86-fenv-mxcsr; stress-ng 0.21.04 rebuilt with the fixed header 5/5 pass (stock header 0/2).
- 2026-12-07 laptop: two NVMe hangs on the stock base (no #956/#1020), second forced reset left 33 cross-linked files +
  1 unreadable inode (evidence t15585/laphang). Building on VM 108: all fixes + NVMe commits (haiku-all 2027-6) and
  stock + NVMe (haiku-nvbase 2027-5) for the laptop.
- close: still present in stress-ng 0.22.02 and master (2026-12-03): int fds[65536] on a default-attribute pthread stack.
- 2026-12-07 20:33 VM 108, all fixes (2027-6 kernel), bigheap run 7: PANIC "ASSERT FAILED vm_page.cpp:2422: waiter.requested ==
  waiter.reserved" in reserve_pages() <- vm_soft_fault <- user page fault (stress-ng). = the open reserve_pages race, now
  reproducible with bigheap. A reservation waiter returned from thread_block() unsatisfied (still on the waiter list, on
  its stack). Every thread_unblock() of a waiter in vm_page.cpp happens only when it is satisfied and the wait is not
  interruptible, so something else wakes it. Debug kernel (RESV-DBG: wake status + counters; SEGV-DBG: silent SIGSEGV
  kills) running in a snapshot (bhdbg2.sh). Backtrace: upstream-notes/reserve-pages-assert-bigheap-panic.txt.
- bigheap SIGSEGV: stress-ng's own SIGSEGV handler never runs and the kernel logs nothing (user faults are not logged,
  logFaults = !isUser). Side finding: handle_signals() ignores setup_signal_frame()'s result; on failure the signal is
  dropped with its mask applied (Linux: force_sigsegv). Waiting for the debug kernel.
- bigheap root cause narrowed (debug kernel, VM 108, 2026-12-07 20:49): stress-ng's MAIN process (not a stressor)
  takes a genuine fault on a bad pointer -- run 2: execute at 0x41830, run 3: read of 0x1 -- then its SIGSEGV handler
  faults again reading 0x1 (SIGSEGV blocked in the handler -> forced -> team killed, silently). `timeout` dies of the
  re-raised signal. No RESV-DBG (no spurious reservation wake) in those runs: separate from the reserve_pages race.
  0x41830 looks like an unrelocated PIE pointer (the value stored in the file). relocheck.c (64 KiB of relocated
  pointers, forks every second, sleeps; run during bigheap) stayed intact 5/5: simple "COW page re-read from the file"
  not reproduced. Next: area names of ip and address (debug kernel v3, running).
- reserve_pages race CONFIRMED (debug kernel v2, VM 108, 21:02 and 21:08): a waiter woke from thread_block() with status
  B_OK, unsatisfied (requested 5, reserved 1 / 3) and STILL the head of sPageReservationWaiters. Once a later
  wake_up_page_reservation_waiters() completed it between the dprintf and the ASSERT (no panic); once it panicked. In
  vm_page.cpp a waiter is only thread_unblock()ed after being satisfied and removed, so another subsystem unblocks the
  thread with B_OK (a stale wake-up from an earlier mutex/rw_lock/condition-variable wait). Debug kernel v3 records the
  caller of thread_unblock_locked() in the thread (running).
- bigheap area names were missing in v2: addresses 0x1/0x41830 are below USER_BASE, so vm_page_fault() never fetched the
  address space (the "DMZ" branch). v3 uses VMAddressSpace::GetCurrent() in the hook.
- bigheap SIGSEGV (separate from the reserve_pages race, 7/20 with that fixed): stress-ng's main process reads through a
  NULL FILE*: libroot fwrite() +0x78984 "testb $0x80,0x1(%rcx)" (stream NULL) or jumps to 0x41830; its handler then faults
  in fileno(NULL) (+0x743c0). Relocated pointers in a data segment hold 0 in the file (RELA addend in the table), so a
  NULL stdout/log FILE* and a raw 0x41830 both look like a modified private page of a data segment reverting to its
  file contents, in the main process of a heavily forking program under memory pressure. The no-swap cache's Write()
  fails, so the page writer cannot clean such a page. relocheck2.c (bigheap-like children + parent checks own table and
  libroot's stdout every 100 ms) running in a snapshot.
- 2026-12-07 22:4x bigheap SIGSEGV vs swap (VM 108, 2027-9): swap OFF -> bigheap 0/10 SIGSEGV (1 rc=2); swap ON -> 3/10 (earlier
  7/20). Strong lead: upstream PR #966 (merged 2026-12-07, after our base), b6af0864 "count swap slots merged into an existing
  swap block": slots adopted in _MergeSwapPages() lost -> swapped-out page of a forked parent's data segment reads back as
  file contents. Testing #966 on top of the batch (swaptest108.sh). Also: relocheck2 with swap on hung VM 108 twice (no panic
  logged) on 2027-9 -- check whether #966 cures that too.
- VM 109 wide tests on haiku-all 2027-6 (x86_gcc2): repro OK, iperf3 358/0, fs churn 5/5 same, random mix 90 rounds 5 fail
  (lockbus x2 = known on stock; alarm x2, pipeherd verification x1 = baseline on stock running), 5 reboots OK, 0 panics
  ("panic lines" counted boot-time "kernel debugger extension" messages).
- 2026-12-07 23:08 PR #966 (upstream swap accounting, 5 kernel commits) on top of the batch (haiku-all3 2027-10, VM 108,
  swap on): bigheap 20/20 rc=0 (before: 3/10 and 7/20 SIGSEGV); relocheck2 idle 3/3, no hangs. => the bigheap SIGSEGV is the
  swap-slot loss fixed upstream by b6af0864; nothing of ours to submit; note it in the batch write-up (needs base update).
- VM 109 stock baseline of the mix failures: alarm (sleep/alarm($RANDOM)) fails 2/5 in mixes on stock too (0/5 alone):
  pre-existing, timing under load. pipeherd verification failed once on stock too (with hdd/mmapcow/udp): pre-existing,
  open (feature-gaps/follow-up). udp sendto EDESTADDRREQ 5/5 on stock, not seen with the batch (fixed by batch udp patch).
- 2026-12-07 23:27 batch + PR #966 (2027-10): D-vm-mem PASS 32, FAIL 0, SKIP 3; 0 panics. Rolled back, snapshot deleted.
- 2026-12-08 01:xx kernel-fifo-serialize-readers: VM 109 (x86_gcc2) pipeherd 4 0/10 vfail (stock 6/10); VM 108 x86_64 does not
  reproduce (stock 0/10). pipeherd 2 + hdd 2 on the fixed kernel: stress-ng did not exit (killed at 100 s), VM hung on both
  VMs. KDL (VM 109): NOT fifo -- syslog floods "vnode 3:3193935 is busy!" (2 vnodes, hdd temp files); both page writers
  running, vnode undertaker / stress-ng / mkdir waiting on one mutex 0x82960bd4 (VFS livelock). Stock comparison running;
  whether the fifo fix makes it more likely is open. Evidence t15585/fifofix/vm109-fixed-2-prev.txt.
- ipv4/ipv6 raw close panic: 3/10 on stock VM 108. Debug ipv4 module: raw not in list (list empty), no free-without-close,
  no double open => two concurrent ipv4_close() of one socket from two close() syscalls. rawdbg2 (FD-DBG in close_fd)
  running to tell one descriptor closed twice from two descriptors for one socket.
- 2026-12-08 VM 109 amended fifo fix (2027-14): pipe/fifo/sigpipe/pipeherd x3 all pass; splice/tee skipped; 0 panics.
- 2026-12-08 VM 108 regression of haiku-all5 2027-16 (batch + reserve-pages + PR 966 + fifo 0d2aa2ce + dup fix), running:
  bigheap 10/10 rc=0; A 17/1 (pty tcflow, as before), B 21/2 (sigsegv, sigxfsz, as before), C 19/0.
- 2026-12-07 21:03 laptop on haiku-all 2027-6 (old batch, before reserve-pages/fifo/dup fixes) hung hard in random-mix round 1
  (crc fma vecwide session funccall madvise), within seconds; user power-cycled 04:20, no previous_syslog. Earlier lapwide steps:
  netbench x3 ok, netsoak 29/194 jumbo UDP -P 2 timeouts (needs nvbase baseline), fs churn 5/5 same, selfbuild libiconv error.
- 2026-12-08 VM 108 all5 2027-16 full regression A-G: no panics; same fails as the gate run except syscall now passes and
  resources failed 2/2 (stock: failed 1/2 once, hung twice) -> res108.sh comparing stock vs all5. Laptop: lapwide2.sh on all5.
- 2026-12-08 VM 109 all6 2027-17 full regression: madvise panic (-> kernel-vm-mlock-wired-range-race), otherwise as gate
  (pty, sigfpe, sigxfsz, close, rlimit; lockbus 1/2 as on VM 108; syscall now passes). D rerun with the fix: gate109c.sh.
- 2026-12-08 stock resources panic on VM 108 = enter_userspace fork TLS fault, already fixed by kernel-fork-tls-user-memcpy.
- Open (2026-12-09, laptop on all7 2027-18): app_server thread of a killed ShowImage (25-Res.jpeg, 1.7 GB reduced
  bitmap) spun in the kernel for ~25 min (~1300 s kernel time), then finished on its own (no reboot): system profiler 100% in delete_area -> vm_delete_area -> VMCache::Delete(),
  1 sample in vm_page_free_etc (time goes elsewhere in the page loop; why ~1000x slow is unknown). New GUI apps hung (app_server lock), listarea on
  app_server hung. Before: 24 runs of touching 30 GB anonymous memory (swap in use), ShowImage with the 1.7 GB bitmap quit via scripting
  and kill -9 of ShowImage instances. Not reproduced on VM 108 stock (1-2 GB BBitmap + 3 GB pressure + kill -9).
  Stock or batch patch: unknown (none of the batch patches touches VMCache::Delete; unmap-writeback only changes
  non-temporary caches in delete_area). Needs a repro (all7 vs stock) with a profile of the slow delete.
- Open (low): stress-ng resources instance killed by SIGSEGV under memory exhaustion (all7 1/5, all5 gate 2/2): a page fault
  that cannot get memory gives SIGSEGV; Linux OOM-kills (SIGKILL) or SIGBUS. Not a panic; look at later with RLIMIT/OOM gaps.
- 2026-12-08 laptop nvbase 2027-5 (stock + NVMe) 30 min loopback netsoak: 194 runs, 29 timeouts = identical to the batch
  kernel 2027-6 (15x UDP -l 8972 -P 2, 14x UDP -b 2G -l 60000 --bidir) -> pre-existing UDP loopback stalls, not the batch.
  checkfs -c /boot: 0 errors, 2049 blocks could be freed (leaked by the hard resets).
- 2026-12-08 laptop all7 2027-18 (lapwide3): every stressor alone x2 (incl. madvise), crash round x5, random mix rounds 1-81
  ok except 27 (timeout), 46 (rc=2), 54 (rc=3); round 82 (pipeherd + hdd) hung = pre-existing busy-vnode livelock
  (upstream-notes/vfs-busy-vnode-page-writer-livelock.md). lapwide4: 30 min more mix without the pipeherd+hdd pair, 10 reboots.
- 2026-12-08 laptop all7 lapwide4: 30 more mix rounds (pipeherd+hdd pair excluded), 1 not rc 0 (lockbus 1/1 failed, as on
  the VMs); 10 reboots all back on 2027-18, 0 panics (the script's "panic lines" counts were the 5 "kernel debugger
  extension ... loaded" boot lines per boot, a grep false positive). Laptop stays on all7.
- 2026-12-08 final A-G regression on the exact final kernels (VM 108 all7, VM 109 all8): 0 panics on both; only known
  fails: close (needs the stress-ng patch), pty (tcflow gap), rlimit + sigxfsz (RLIMIT gaps), sigsegv (108), sigfpe
  (109), lockbus 1/2 (both). Identical between the two VMs except sigsegv/sigfpe.
- 2026-12-08 completeness review of all 21 patches: recorded in each STATUS; changes: mlock-race field rename (build
  checked), tty tcdrain comment/message (comment only). Follow-ups in feature-gaps.md.
