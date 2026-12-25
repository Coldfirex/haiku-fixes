**State: MERGED 2026-12-25 as #2013 (6ad8872a93).**

# port-select-readlock: poll()/select() take the descriptor table read lock (air/OS ca687070e8, airos-works/haiku#227)

Claimed by perf-scaling (4b00da), IN-PROGRESS "Ports of air/OS kernel scaling fixes" (USER 2026-12-23: port all three).
Branch port-select-readlock a41938d225 on origin/main (author jmgasper, 2026-11-27; Ported-from + Ported-from-license: MIT).
Test copy port-select-readlock-3596 2ee7d4abea = 4e920a21cf (nightly build hrev60072+3596) + the same change.

## The problem
select_fd() and deselect_fd() took io_context::lock as a WRITE lock for every descriptor of every poll()/select()
call, so one thread polling many descriptors serializes every read(), write() and other descriptor lookup of the
whole team (they read-lock it), and two pollers serialize each other.

## The change
- select_fd()/deselect_fd() read-lock io_context::lock; the select_infos list is protected by a new spinlock
  io_context::select_infos_lock (placed after select_infos: unix.cpp only uses ->lock, whose offset is unchanged).
- Other writers of select_infos (remove_fd, dup_fd, dup2_fd, vfs_resize_fd_table) hold the write lock, so they
  exclude the read-locked pollers; the context free has no concurrent users. close_fd() is already called unlocked.
- Hand placement: RenkuOS's io_context has first_free_fd, so the new field is placed by hand. 22 +, 6 -.

## Overlaps
- #1801 (bfs-reset's, vfs-deselect-disconnected): same functions, compatible; whichever merges second rebases. bfs-reset 2026-12-24: every select_infos writer in #1801 r3 (3c7f45d650 + 6026a916c7) holds the write lock; only deselect_fd() is changed by both. If #1801 merges first, the #2013 rebase keeps its range check + context->fds[fd] lookup and swaps the write lock for read lock + select_infos_lock.
- #1953 (vfs.cpp, advisory locks) and #1869 (fd.cpp/vfs.cpp, empty I/O vectors): different hunks. No open PR touches vfs.h.

## Tests (kernel only swapped: copy of the stock haiku package, kernel md5 of the running system checked)
evidence/polcontend.c: N readers pread() 1 byte of /dev/zero; one thread poll()s/select()s 64 idle pipes, timeout 0.
Means in evidence/polcontend-summary.txt (5 s runs, 3 runs where n=3).

| machine | test | base reads/s | fix reads/s | base calls/s | fix calls/s |
|---|---|---|---|---|---|
| VM 108 x86_64, 2 vCPU | 4 readers, no poll (control) | 7.78 M | 7.69 M | - | - |
| | 4 readers + poll | 5.07 M | 7.44 M | 74 | 1474 |
| | 4 readers + select | 4.21 M | 8.06 M | 59 | 1474 |
| VM 109 x86_gcc2, 2 vCPU | 4 readers, control | 6.40 M | 6.34 M | - | - |
| | 4 readers + poll | 4.18 M | 6.00 M | 71 | 1396 |
| | 4 readers + select | 3.49 M | 6.15 M | 59 | 1308 |
| laptop x86_64, 8 CPUs | 8 readers, control | 10.34 M | 10.43 M | - | - |
| | 8 readers + poll | 1.11 M | 9.74 M | 579 | 7106 |
| | 8 readers + select | 1.23 M | 9.42 M | 372 | 4751 |

stress-ng 0.21.04, --verify: poll, pipe, fifo, dup, fd-fork, sock, sockpair, pipeherd (VMs, 4 x 60 s) and poll, pipe,
fifo, dup, sock (laptop, 8 x 45 s): all passed on base and fix, same bogo ops within noise. fd-race and eventfd are not
implemented on Haiku (skipped). --close crashes in stress_close_func on BOTH kernels (pthread stack overflow, fixed
upstream by merged/stress-ng-close-fds-heap, not in the pinned 0.21.04); debug_server holds the crashed teams, killed by hand.
No panic/assert in any syslog. Machines back to stock after (VM rollbacks; laptop stock haiku + haiku_devel, b661f318).

## Soak
- VBox x86_64 (2 vCPU), fix kernel 7bf5b931 in a copy of the stock 3596 package, host snapshot first: 30 min stress-ng
  poll 2 + pipe 2 + sock 1 + dup 2 + fd-fork 1 + sockpair 1 + pipeherd 1 with --verify, polcontend poll/select loops
  alongside (load 17): passed 10/10, failed 0; polcontend 16 loops, none failed; no panic/assert/debugger line in the
  syslog. Snapshot restored after (stock b661f318). evidence/vbox-x86_64-soak-30min.txt.
  A first attempt at 09:16 printed nothing after the kernel check (its ssh call returned at once; the restore removed
  any trace). The rerun with liveness checks found the VM up and ran the full 30 min: a connection problem, not the kernel.

- VM 109 x86_gcc2, fix kernel 07332007, 2026-12-24 10:19: no panic/assert, polcontend 169 loops all passed, stress-ng
  "passed 10, failed 0", but "sockpair: socket_pair read error detected, failed to read expected data" x5, after which
  stress-ng's own failure limit stopped all stressors at about 179 s of 1800 (sock at 299 s). Not counted as a soak.
  Cause: a stress-ng false alarm, not this change. stress-sockpair (0.21.04 and upstream master) uses SOCK_STREAM and
  checksums each read() as if it were one 4096-byte write; a stream socket keeps no write boundaries. Proven on the
  STOCK kernel (VBox b661f318) with evidence/sockn.c, the same loop plus a byte-exact check of the stream: idle 120 s,
  624,573 checksum failures, 0 bytes wrong; under load 240 s, 3,051 failures, 0 bytes wrong. Each run of failures
  starts at one 4095-byte read, after which every read is one byte out of step. evidence/sockpair-false-alarm-vbox-stock.txt.
  (Checked with alan-6b, who owns the stress-ng batch: an upstream stress-ng fix, not a kernel one.)
- VM 109 x86_gcc2 rerun without --sockpair, fix kernel 07332007, 30 min (17:10-17:40 VM time): poll 2, pipe 2, sock 1,
  dup 2, fd-fork 1, pipeherd 1, --verify, polcontend loops alongside (load 14): passed 9/9, failed 0, full 1800 s;
  polcontend 73 loops, none failed; no panic/assert/debugger line. Rolled back (stock 0433ef4d), snapshot deleted.
  evidence/vm109-x86_gcc2-soak-30min.txt.

## Completeness review (port), 2026-12-24

- Every user of io_context::select_infos (grep over src/system/kernel, src/add-ons, headers/private):
  remove_fd() (fd.cpp 454), dup2_fd() (533) and vfs_resize_fd_table() (vfs.cpp, called with the write lock) take
  the lists away or replace the array under the WRITE lock, so they exclude every read-locked select_fd()/
  deselect_fd() and need no spinlock. dup_fd() (502) does not touch the lists. select_fd()/deselect_fd() change a
  list only with the read lock AND select_infos_lock. vfs_free_io_context() frees the array when the team is gone.
  port.cpp, sem.cpp, thread.cpp have their own select_infos fields, unrelated.
- The select_fd() "closed meanwhile" path: the info was never put on a list, so deselect_select_infos() on it
  without any lock is safe (comment added).
- deselect_fd(): the "not found" return leaves through the spinlock and read-lock guards; the lists are only
  walked under the spinlock; fd_deselect() is called after both are released, as before.
- Locks: no blocking call under the spinlock (two pointer stores, a list walk); acquire_select_sync() is
  taken before it. Order rwlock (read) -> spinlock everywhere. InterruptsSpinLocker as for other spinlocks
  in fd.cpp; nothing takes it from interrupt context.
- Creation: io_context is only made by vfs_new_io_context() (malloc + memset), which now initializes the
  spinlock; fork copies descriptors through it.
- ABI: io_context is in the private kernel header vfs.h; no add-on uses it (grep), so the struct change
  ships with the kernel only.
- 32/64-bit: one spinlock field; built x86_64 (gcc 13) and x86_gcc2 (gcc 2.95), 0 warnings.
- Style: tabs, no added line over 80 columns, comments accurate; file headers unchanged (Haiku MIT).

## REVIEW.md pass, 2026-12-24

- §1.1/1.2: Signed-off-by and Assisted-by in the commit. §1.3: ported: Ported-from (repo, full sha, files) +
  Ported-from-license: MIT; air/OS is MIT like the files' headers; author jmgasper and date kept.
- §1.4/1.5: How this was tested and summary in PR.md.
- §2: 3 files, +22/-6: small.
- §3/§4: core kernel locking: stress (stress-ng fd/poll mix on both archs), 30 min soaks, real hardware
  (laptop 8 CPUs), A/B numbers, revert plan (single commit, git revert).
- §3 Tier 1: x86_64 (VM 108, VBox, laptop) and x86_gcc2 (VM 109).
- §9: error paths unchanged; locks reviewed above; lifetimes: lists still owned by the table, freed with it;
  widths ok; ABI private.
- Speed (reviews-weigh-speed-costs): no slower workload found; the control (readers without poll) is equal
  within noise (VM 108 7.78M vs 7.69M reads/s, laptop 10.34M vs 10.43M).

## Duplicate check, 2026-12-24
Open PRs on fd.cpp, vfs.cpp, vfs.h: #1916 (merges clean), #1770 (conflict only in PluginManager.cpp, unrelated), #1801
(bfs-reset's, same function: whichever merges second rebases; told bfs-reset). Search for select_fd/deselect_fd/select_infos: only #1801 and
merged #1558 (different change). Merges clean with main 656e11cb20.

## SUBMITTED 2026-12-24 as RenkuOS/Source#2013 (Coldfirex:port-select-readlock, a41938d225)

## Rebase after #1801 merged (7f0eaa24), 2026-12-24
Local head 348e81fdb2 on main bac79fed01 (author and date kept). One conflict, in select_fd(): kept #1801's
O_DISCONNECTED check under the read lock. disconnect_fd() is the only place that sets O_DISCONNECTED and takes a slot's
infos, and its only caller (vfs.cpp, unmount path) holds the context WRITE lock, so it still excludes a read-locked
select_fd() of the same context; across teams each slot is cleared under its own context's write lock, as before.
deselect_fd() merged by itself: #1801's range check + context->fds[fd] lookup (a plain table read, covered by the
read lock) with the read lock and select_infos_lock. Every other select_infos[] user holds the write lock
(remove_fd, dup2_fd, disconnect_fd, vfs.cpp 2095 read under the caller's write lock). Commit message names
disconnect_fd() and the kept check. +24/-6, 80 columns.
NOT PUSHED YET: retest first (kernel from the rebased branch on main; polcontend; stress-ng poll/pipe/dup/fd-fork/sock
mix; #1801's disconnect reproducer from packetdrill/STATUS F5; x86_64 and x86_gcc2), then force-push with lease from
a41938d225 and tell pr-watch.

## Retest of the rebased head 348e81fdb2, x86_64 (VM 108, 2 vCPU, stock 3596 userland), 2026-12-24
Kernels built from main bac79fed01 (base) and 348e81fdb2 (fix); loaded kernel md5 checked against each build. evidence/rebased-vm108-x86_64-retest.txt:
polcontend 4 readers x 64 pipes: poll 70 -> ~1,350 polls/s, select 60 -> ~1,240 selects/s (reads/s 4.7 M -> 7.2 M). stress-ng poll/pipe/dup/fd-fork/sock 60 s --verify (no fifo:
alan-6b's early-stop bug): passed on both. #1801's f5stress (30 forced unmounts under poll) and kqtest (exit/exec, 10 cycles): failures 0, checkfs 0 on both.
No panic/assert lines.
The mix showed poll bogo ops 2.37 M (base) vs 0.10 M (fix). Rerun (evidence/rebased-vm108-x86_64-poll-mix-rerun.txt), poll alone and the mix twice each per kernel:
poll alone base 8.34/7.26 M, fix 8.58/6.95 M; mix base 2.47 M then 0.12 M, fix 2.70 M then 0.09 M; poll+pipe 30 s base 1.77 M then 0.06 M, fix 1.80 M then 0.06 M.
The drop is a bimodal stress-ng scheduling state in the mix that the base kernel shows equally; not caused by the patch.
Pending: the same retest on VM 109 (x86_gcc2), then force-push.

## 12akakor 2026-12-24 20:51Z: "Approve once rebased" (issuecomment-8046014571)
Request 1 (keep #1801's O_DISCONNECTED check under the read lock, then readLocker.Unlock(); no ref_count decrement at the end of select_fd()): already so in 348e81fdb2.
Request 2 (rerun polcontend, stress set, kqtest, #1801 poll/disconnect cases): x86_64 done (above); x86_gcc2 on VM 109 queued.
Non-blocking "(#227)" -> "air/OS #227": fixed, local head cc24ea7ca3 (comment only, same line count; author jmgasper and date kept).
After the 32-bit rerun: force-push cc24ea7ca3 with lease a41938d225, "Howdy!" reply with both arches' results, new head to pr-watch. Second approval (§4) needed.

## Ponytail audit (commands/ponytail-audit.toml), head cc24ea7ca3 vs main bac79fed01, 2026-12-24 (read-only)
What this repo does: the change (fd.cpp select_fd()/deselect_fd(), io_context in vfs.h/vfs.cpp) lets poll()/select() add and remove their select_info under the io_context READ lock plus a new per-context spinlock, instead of the write lock. Load assumed: many threads of one team doing read()/write()/get_fd() while others poll() the same or other descriptors (servers, the stress-ng fd mix), on 1 to many CPUs.
Map: entry points select_fd()/deselect_fd() (from common_poll/common_select, wait_for_objects). Shared state: context->select_infos[] slot lists. Every user found by grep: writers remove_fd (fd.cpp:466 write lock), dup2_fd (545 write lock), disconnect_fd (only caller vfs.cpp:2075 area, WriteLocker), vfs_resize_fd_table (vfs.cpp write lock, frees the old array), context free (vfs.cpp:3850 write lock); select_fd/deselect_fd (read lock + select_infos_lock). Only one io_context creator (vfs_new_io_context, initializes the spinlock). Port/sem/thread select_infos are different lists, untouched.
Must fix: none.
Should fix: none.
Nice to have:
1. **Concurrency logic without an in-tree test** (fd.cpp:768-808, 821-853). What: the safety rests on "every list writer holds the write lock". Problem: a future writer added under the read lock alone would race select_fd() (case: a new helper that clears select_infos[fd] from a read-locked path loses an info, then a poll() never wakes). Fix: the comments in vfs.h and select_fd() state the rule; an in-tree test is optional (RenkuOS rules) and the reproducers (polcontend, f5stress, kqtest) live in hf. If we skip it: only a future change can break it; reviewers have the comment.
2. **deselect_fd() walks the slot list with interrupts off** (fd.cpp:841-852). What: the walk moved under an InterruptsSpinLocker. Problem: O(n) in the number of threads polling the same descriptor of one team, with interrupts disabled (case: 500 threads polling one socket: ~500 pointer hops, a few microseconds). Fix: none needed at real n; the walk was there before under the write lock. If we skip it: microsecond irq-off windows only at extreme fan-in.
Verdict: ready as far as this audit goes; no correctness, data-loss or scale problem found; the write-lock rule is documented where the next writer will look.
Lean: -0 lines possible (+24/-6, no new helpers or layers; the spinlock is the smallest addition that keeps two read-locked selectors ordered).
Not checked: arm64/riscv64 builds (no change specific to them); fs_shell/kernelland_emu (they don't use io_context); wait_for_objects() callers beyond poll/select were read only up to the select_fd() call.

## x86_gcc2 retest of the rebased head (VM 109), and force-push, 2026-12-24
evidence/rebased-vm109-x86_gcc2-retest.txt: polcontend poll 72 -> ~1,330/s, select 59 -> ~1,310/s; stress-ng mix passed on both; f5stress + kqtest 0 failures, checkfs 0, both; no panic/assert.
Force-pushed cc24ea7ca3 with lease a41938d225 (fork head checked first). "Howdy!" reply with both arches: issuecomment-8048165858. Waiting for 12akakor's approval + a second approval (§4).
12akakor APPROVED cc24ea7ca3 2026-12-24 22:38Z (pullrequestreview-6501701144), 1/2; second approval needed (§4).

## MERGED

2026-12-25 09:03Z: #2013 merged by the maintainers as 6ad8872a93 (pr-watch).
