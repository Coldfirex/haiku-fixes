# nvme_disk: lost command hangs the system forever (draft, not posted)

Seen 2026-12-03 on the laptop (Dell XPS 15 9560, SK hynix PC300 1 TB
NVMe, RenkuOS hrev60072+1418, x86_64, stock kernel and stock BFS on the
NVMe boot volume). While `package create` wrote a package file (6.7 MB written so far) (after
~50 s of CPU-only compression), every write to the boot volume hung for
15+ minutes; reads and ssh kept working; no disk activity.

KDL:
- `package` thread: waiting on cvar "nvme".
- "bfs log flusher": Journal::_WriteTransactionToLog -> fd_ioctl ->
  nvme_disk_ioctl -> await_status(nvme_disk_driver_info*, nvme_qpair*, int&)
  (B_FLUSH_DRIVE_CACHE -> nvme_disk_flush).
- block notifier/writer, nvme page writer: idle.

Driver facts (nvme_disk.cpp at a44e5870, same logic upstream):
1. await_status(): interrupt mode gives up after 4 x 5 s
   (nvme_qpair_fail, B_TIMED_OUT); but once `polling > 0` (switched after
   missed interrupts) it loops forever: a command that never completes
   hangs its caller permanently, and with it the whole BFS journal.
2. APST is enabled; on this drive the table is "6420 6420 6420 6420":
   ps4 (0.006 W, non-operational, enlat 1000 us, exlat 5000 us) after
   100 ms idle. Hypothesis (unproven): the controller loses a command
   after waking from ps4. Linux has a quirk history for APST on some
   drives (and the nvme_core.default_ps_max_latency_us workaround).
3. The hung session's syslog could not be written (same volume), so we
   do not know whether "timed out waiting for interrupt" / "switching to
   polling mode" were logged first.

Possible directions (to discuss, nothing done):
- bounded wait in polling mode too (fail the qpair after N seconds), so a
  lost command becomes an I/O error, not a system hang (BFS then goes
  read-only, cf. our #2 journal I/O error fix);
- a way to limit/disable APST (driver setting), to test the hypothesis;
- log to the serial/debug output when switching to polling mode.

Diagnosis run (2026-12-03, stock drivers, user's choice): t15585/lap/nvflush.c,
lapnvme.sh: (1) drive-flush ioctl on the raw device after idle times of
110 ms .. 60 s, 90 min; (2) same with 4 KiB write + fsync on /boot, 90 min.
No "polling mode" or "timed out waiting for interrupt" in the surviving
syslogs (the hung boot's log was lost).
VM control (virtual SCSI disks, stock kernels, stock bfs scratch volume):
30 x "package create" of the full haiku package tree + a small write every
5 s, on both VMs (crash/pkgrepro-x64.txt, pkgrepro-x86.txt): no hang, no
delayed small write, checkfs clean. Consistent with an NVMe-only problem.
Laptop repro attempts, stock drivers (2026-12-03), no hang:
- 992 raw drive flushes after 110 ms .. 60 s idle: worst 7 ms, no errors
  (t15585/lap/lapnvme-raw.txt).
- 20 x "package create" (41 MB) on /boot with 0..60 s idle between rounds:
  all rc=0, 87..163 s (t15585/lap/lappkg.txt).
So it is rare (one hit in a day of package builds on this laptop).

## Second occurrence (2026-12-03 ~20:57, original kernel eaec3364, 17 min uptime)
During `package create` of a 41 MB package on the NVMe boot volume (right after
a jam kernel build): "Failed to read data: General system error", package file
left at 27 MB, then every disk-touching command (df, ps) hangs; ssh and
cached commands (uptime) still work. KDL traces requested from the user.
KDL (photographed from the screen; photos not included):
- "bfs log flusher" (37): Journal::_LogFlusher -> _FlushLog -> _WriteTransactionToLog
  -> writev_pos -> common_vector_io -> file_vector_io -> vfs_write_pages ->
  IORequest::Wait. A plain log WRITE that never completes (not a cache flush).
- `package` (1682): close -> bfs_free_cookie -> Transaction::Start -> Journal::Lock
  (mutex), i.e. blocked behind the log flusher. The user stack is in
  BPackageWriter teardown (BFile close) after the failed read.
- bash 1688, 1693 and screen_blanker 1684: waiting on cvar "nvme" 0xffffffff82c607f8
  (same object) - I/O issued straight to the qpair, never completed.
- block_caches: one cache (boot volume); USB stick not mounted yet.
CONCLUSION: not flush-specific. Commands of every kind stop completing. Matches
driver fact 1: the first command timed out in interrupt mode (the read that failed:
"Failed to read data") and the qpair switched to polling, after which every command
waits forever. The root question is why the controller stops completing commands
(APST transition is still the prime suspect); the hang-forever is the driver's
polling loop having no timeout.
After the reboot: the laptop test clone's .git/index came back with garbage
contents ("unknown index entry format 0x70730000"): metadata replayed, data not
written (BFS journals metadata only; see #4 ordered data). Repaired (index
rebuilt, git fsck clean); kpkg staging dir verified identical to the -9 package.

## Third occurrence (2026-12-03 22:01, original kernel eaec3364, 1:09 uptime at check)
Same step as the second: `package create` of the 41 MB package right after a jam
kernel build; package stopped at 26,549,973 bytes (second: 27,594,714). Network and
cached commands work; ps / syslog reads hang. Sequence today on the laptop: kernel
build + package create at 20:37 ok, 20:57 HANG, 21:21 ok, 21:41 ok, 22:00 HANG
(2 of 5). Earlier 20 package-only loops + 992 flushes did not hang: the jam build
right before (heavy write-back) seems to matter.

## Fourth occurrence (2026-12-04 ~05:40, test kernel 7f42205b = page-writer fix1 build, 13 min uptime)
Again during `package create` (second package of laptpw.sh, after two 2 GB dd runs to the
USB stick on this boot; the 120 s quiet wait was only before the first package).
4 of 4 hangs happened inside `package create` of the 41 MB system package on the NVMe.

## Source analysis (2026-12-04, nvme_disk.cpp / libnvme at a44e5870)
- Queue pairs are mutex-protected (nvme_qpair.c submit/poll); full queues park requests in
  queued_req and resubmit them from poll. No lost-completion race found in the driver.
- await_status(): interrupt mode waits 5 s per try; on a timeout it bumps `polling`, and after
  4 timeouts fails the queue (B_TIMED_OUT). Once `polling > 0` it waits 1, 2, 4 ... 5000 ms per
  poll with NO limit: a command the controller never completes blocks forever. Any interrupt
  sets polling = -1 again. A permanent hang therefore means: the controller stopped completing
  commands on all queues and raised no more interrupts (KDL: several threads on the same
  "nvme_disk interrupt" condition variable, a log write in IORequest::Wait).
- The driver never reads CSTS (controller fatal status) and never resets the controller. Linux
  does both on a timeout ("controller is down; will reset") and recovers.
- APST table "6420 6420 6420 6420": from every state, go to PS4 (non-operational, entry 1 ms,
  exit 5 ms) after 100 ms idle (same rule as Linux). `package create` (single-threaded zlib
  compression between reads/writes) makes I/O bursts with ~100 ms gaps: many PS4 entries/exits
  per second. All 4 hangs were inside `package create`.
- Linux precedent: SK hynix drives hang with APST and get NVME_QUIRK_NO_APST (2025 linux-nvme
  thread, IdeaPad Pro 5 SK hynix HFS001TEJ4X112N: NO_DEEPEST_PS was not enough, NO_APST or
  nvme_core.default_ps_max_latency_us=0 was stable; Dec 2025 patch for SK hynix BC901).
  Similar NO_DEEPEST_PS quirks: Kingston A2000, WD, Samsung on Dell. No PC300 entry found.
HYPOTHESIS: this PC300 (Dell laptop) loses commands around APST transitions to PS4; Haiku
has no timeout/reset path, so the loss becomes a permanent hang.
PLAN: (1) stream /var/log/syslog over ssh during laptop jobs, so the next hang shows the
driver messages (timeout / switching to polling / queue failures) that never reach disk;
(2) test driver with APST disabled, 10 package-create cycles (observed hang rate ~3 in 8);
(3) robustness fix independent of the cause: bounded polling + read CSTS + controller reset
and resubmit, like Linux; optional quirk table entry (NO_APST) for this PCI ID.

## Occurrence 5 (2026-12-04 06:33, laptop, kernel 7f42205b = page-writer fix1 test kernel)
- `package create` of package -15 (41 MB, NVMe), after a jam kernel build and a 120 s idle wait.
  It printed "Failed to read data: General system error" and then hung; the system stayed usable.
- PARTIAL hang: everything served from the cache works (ssh, ls of cached dirs, ps), every write
  to the boot volume (touch in ~, /tmp) and every uncached read (stat in kpkg/x) blocks forever.
  /var/log/syslog stops at 06:32:5x: the syslog daemon blocks too, so the driver messages
  (timeout / polling) never reach the file. In the earlier hangs the same mechanism hid them.
- ps -as: package (601), find, touch all in "wait" on non-semaphore objects (condition variables
  or mutexes); page writers, block notifier and bfs log flusher idle (no sem). No nvme thread
  exists (I/O completes in the caller's context).
- Needs KDL on the laptop screen (syslog ring buffer, bt of the stuck threads, ints twice).
  ps dump: t15585/lap/jt/ps-stuck-1204.txt.
### Hang 5 KDL capture (photos PXL_20261204_1354..1356, user's downloads folder)
syslog ring buffer (never reached /var/log/syslog):
  nvme_disk: timed out waiting for interrupt! (x2)
  nvme_disk: switching to polling mode, performance will be affected!
  nvme_disk: timed out waiting for interrupt! (x2)
  nvme_disk: switching to polling mode, performance will be affected!
  nvme_disk: timed out waiting for interrupt! (x2)
  nvme_disk: read at LBA 84463000 of 16 blocks failed!
  nvme_disk: read at LBA 135272 of 8 blocks failed!
  nvme_disk: I/O failed: Operation timed out
  file_cache: read pages failed: Operation timed out      <- package's "Failed to read data"
  nvme_disk: timed out waiting for interrupt! (x2)
  nvme_disk: switching to polling mode, performance will be affected!   <- last driver line
bt 37 bfs log flusher: Journal::_WriteTransactionToLog -> writev_pos -> vfs_write_pages ->
  IORequest::Wait -> ConditionVariableEntry::Wait  (log write never completes)
bt 601 package / bt 681 touch: Transaction::Start -> Journal::Lock -> recursive_lock_lock (wait
  for the log flusher). Everything that writes BFS piles up behind the one lost log write.
ints: int 122 nvme_disk interrupt handler: handled 0, unhandled 73925, SAME count in both ints
  dumps taken ~10 s apart with I/O outstanding: the controller raises no more interrupts.
  (handled 0: nvme_interrupt_handler returns 0 = B_UNHANDLED_INTERRUPT; cosmetic with MSI-X.)
CONCLUSION: the SSD stopped completing commands. The first commands to see it fail after 4x5 s
(I/O error), but once polling > 0 the next commands (here the journal write) wait forever, and
BFS stops all writers behind the journal lock. The driver never resets the controller.
So: (a) driver fix = bounded wait in polling mode + check CSTS.CFS + controller reset and
resubmit (Linux behavior); (b) cause = still APST (strong suspect) vs firmware/thermal; the
APST-off test decides. Build its package off the NVMe (USB stick or VM) since package create
on NVMe triggers it ~50% of the time now.

## Driver fix draft (2026-12-04, not committed): t15585/lap/nvme-timeout-reset.patch
- libnvme: public nvme_ctrlr_reset_hung() = existing (static) nvme_ctrlr_reset() under the
  controller lock; if the controller already failed, nvme_ctrlr_fail() again so commands queued
  since are completed instead of waiting forever.
- nvme_disk: NVME_COMMAND_TIMEOUT 30 s (Linux default) in await_status() in BOTH modes. On
  expiry: reset the controller once (reset_lock + reset_count, so concurrent waiters do not
  reset twice). The reset completes every outstanding/queued command with ABORTED_BY_REQUEST
  (libnvme does not retry those), so do_nvme_io_request() and flush resubmit once when the
  reset count changed during the wait; trim returns the error. Old behavior removed: failing
  the qpair after 4x5 s without reset (risked stale completions on reused command IDs) and the
  unbounded polling wait. Also caps the polling back-off shift (1 << timeouts overflowed int
  after ~22 waits -> negative timeout -> busy loop).
- Reset returns features to defaults: APST and interrupt coalescing are off until reboot.
- Test-only add-on nvme-stall-test.patch: KDL "nvme_stall <s>" ignores completions for <s>
  seconds (commands stay outstanding, like a silent controller).
- Builds: x86_64 VM 108: 0 errors, same 12 warnings as stock (driver md5 219d4d8b, test
  4741c404). x86 32-bit VM 109: the STOCK driver does not compile (3 errors, nvme_qpair.c
  nvme_mem_alloc_node pointer type); the patch adds nothing new. NVMe is 64-bit-only today.
- Test plan: VM with an emulated QEMU NVMe disk (needs root on the Proxmox host for "args"),
  test build, nvme_stall 40 during a write+md5 loop: expect one reset, resubmission, matching
  data, no hang; then repeated stalls; then the laptop.

## APST-off test (2026-12-04 08:10-08:48, lapapst4): 10/10 cycles clean
Original kernel eaec3364 + nvme_disk with APST disabled (43228c1d, package -16 built on VM 108).
Each cycle: 1 GB /dev/urandom write to ~/t15585 on NVMe, then package create of the 41 MB
system package, sync. All 10 exit 0 (182-196 s; cycle 2 258 s). No driver timeout messages.
Before (APST on): hangs in 5 of roughly 10 package creates over two days (3/8 earlier).
At p=0.4-0.5 per run, 10 clean runs by chance: 0.6% / 0.1%. Strong evidence that APST is the
trigger; an APST-on control with these exact cycles would make it conclusive (deliberate hang
on the OS disk: needs the user's OK). Restored to the stock package afterwards (c1ce2e40).

## NO_APST quirk patch (t15585/lap/nvme-no-apst-quirk.patch, not committed)
NVME_QUIRK_NO_APST (0x10) in nvme_internal.h; quirk entry 1c5c:1285 (SK hynix PC300, any
subsystem) in nvme_quirks.c; nvme_disk sets APST enable = 0 when the quirk is set (still sends
the table) and logs "apst disabled for this controller (quirk)". x86_64 build: 0 errors, same
12 warnings as stock (driver e163db1d). Laptop (original kernel + quirk driver, package -18):
quirk line present on boot; write + package-create cycles see lapquirk2.txt. Restored to stock.

## Reset fix, VM test round 1 (2026-12-04, VM 108 + QEMU NVMe scratch disk)
- BEFORE (stock driver + test stall command, stall "until reset"): 256 MB write + sync still
  hung after 150 s ("timed out waiting for interrupt", "switching to polling mode"), completed
  only after the stall was lifted by hand; data md5 OK. Reproduces the laptop behavior.
- AFTER, first version: PANIC page fault at 0x18 in nvme_qpair_disable <- nvme_ctrlr_reset <-
  nvme_ctrlr_reset_hung (log: t15585/lap/jt/vm108-nvme-reset-panic.txt, from previous_syslog).
  Latent libnvme bug: nvme_ctrlr_reset() and nvme_ctrlr_fail() loop over ALL ctrlr->ioq[] but
  only queue pairs in use are constructed (ctrlr == NULL in the others). Fixed: iterate
  ctrlr->active_io_qpairs.
- Also found by review: libnvme re-enables I/O qpairs lazily (on next submit/poll), and the
  enable is what aborts the old commands. Without forcing it, a request could be resubmitted
  while its old command was still tracked (late abort writes into the resubmitted request or a
  dead stack frame). Fixed: reset_hung_controller() polls every driver qpair after the reset.

## Reset fix, VM test round 2 (with the two fixes; driver a6bd33bf, test build)
- before-write (stock + stall): hung >150 s, finished only when the stall was lifted; md5 OK.
- after: write x3 32-33 s, read 31 s, timed 40 s stall 32 s: each one reset ("command timed out,
  resetting the controller" / "controller reset"), 1-2 resubmissions, md5 OK. No panic.
- Concurrent soak (crash/vm108-nvsoak.txt): 20 rounds, 4 writers x 64 MB + 1 cold reader at
  once with "nvme_stall reset": every round completed in 32-33 s, 1 reset, 1-2 resubmissions,
  5/5 md5 OK. ("error lines 1" per round = KDL iframe dump from entering the debugger.)
- Not covered: real hardware reset (laptop OS disk; needs the user's OK), reset failure path.

## Reset fix v2 on VM 108 (features re-applied after a reset; on the APST quirk)
- Single tests: write 32 s, read 34 s, both md5 OK, "features set again" after each reset.
  BUT the read test lost a write: "write at LBA .. failed!" / "I/O failed: I/O error".
  Race: the reset aborts commands (qpair poll) before reset_count is bumped (after
  set_controller_features); a waiter woken by the abort can compare the count before the bump
  and not resubmit. Also requests submitted during the reset. v1 had the same race, narrower.
  v3: count bumped at reset start and end; was_reset_since() takes reset_lock (waits for a reset
  in progress) before comparing. Error path only.
- soak2 (60 rounds, modes reset/10 s/45 s/none, 1-6 writers + reader): 0 mismatches, 0 unexpected
  (resets exactly where expected, none for 10 s and none-stall rounds).
- trim: not run (fstrim asks for confirmation; fixed for v3).
- failed reset (test mode): no hang; dd returned after 31 s, later I/O fails at once.
  Open question, not from this change: errors reach dd as short transfers ("No space left on
  device" for the write, 0 bytes / EOF for the later read) although the driver sets
  B_DEV_NOT_READY on the IORequest. Check devfs/IORequest error propagation separately.
