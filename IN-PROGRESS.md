# Work in progress

Started and not finished: being investigated, fix written but not submitted, submitted and waiting, or parked.
Work nobody has started is in TODO.md. When an item here is finished, drop it (record it in its STATUS and in
merged/ or submitted/README.md).

## Fuzzing: BMessage, BArchivable, .hpkg/.hpkr readers and BFS images (started 2026-12-12)
Targets 1 to 3 of the fuzzing plan (plan and the targets not started: TODO.md). Fixes are submitted;
move each to merged/ as it merges.
 1. BMessage::Unflatten (every app, every IPC message; also old R5 formats) and BArchivable instantiation.
    IN PROGRESS 2026-12-12 (nvmm-audit): fuzz/bmessage/ (harness, findings). 3 fixes on branches
    bmessage-validate-field-layout, bmessage-validate-converted, dano-message-64bit: submitted as #1299, #1300, #1301; tested
    x86_64 + VM 109 gcc2/x86. Next: BArchivable instantiation; the infinite-timeout auto reply (README "Noted").
    BArchivable instantiation 2026-12-13 (nvmm-audit): fuzz/barchivable/ (harness, archtest, findings 1-47;
    campaign 7 on all fixes found nothing new). 27 fix branches submitted 2026-12-13 as #1374-#1402
    (not #1377, #1378; folders in submitted/). CodeReviewer FAILs on #1375, #1380, #1388 fixed and
    answered 2026-12-13. Submitted 2026-12-14: #1424 (spinner), #1426 (font widths), #1427 (app_server font size).
 2. Package Kit: .hpkg / .hpkr readers. Done 2026-12-13: fuzz/hpkg/ (P1, P2); submitted 2026-12-14:
    #1428 (hpkg-strings-count), #1429 (hpkg-heap-chunk-count). Item 3 (BFS images): 20 PRs submitted
    2026-12-15, #1492-#1496 and #1498-#1512. Open there: none (T and the image-file deadlock: #1666; U: index misses = #1494,
    bad inode ids = #1737). Record: fuzz/bfs/REVIEW-STATUS.md.

## Audit the SMP and scheduler code (user request, 2026-12-12)

- Scope: src/system/kernel/smp.cpp (ICI/IPI paths, smp_*_ici, call_all_cpus,
  the deadlock/timeout handling), arch/x86 SMP bits (APIC IPIs, TLB
  shootdown), src/system/kernel/scheduler/ (load balancing, priorities,
  pinning, cpufreq/cpuidle hooks), thread.cpp sleep/wake paths.
- Known leads: priority-1 spinners delay priority-10 wakeups
  (nvmm-audit/performance.md); x86_cstates latency choices (KDL reboot fix: #1263).
- Found so far: ICI pool assert under a signal storm (#1275); wake-up penalty cycle (#1274); x86 TLB invalidation context skipped for foreign flushes (#1281); latency core index (#1296); set_scheduler_mode root check (#1297). Power saving choose_core NULL candidate (no repro), load/cpufreq read OK: see smp-audit/README.md.
  Open: KDL `cpu N` prints "PANIC: -1/8 CPUs are not trapped in the kernel
  debugger!" every time (photos PXL_20261212_165236672 ff). Cosmetic: after a
  hand-over the new CPU is still counted in sCPUsTrapped (it runs the debugger
  from debug_trap_cpu_in_kdl), so kernel_debugger_loop() sees 8, expects 7;
  expected count should add 1 when sCPUTrapped[cpu] (debug.cpp:875);
  invoke_smp_msg() gets haltCPU NULL in the multicast-self and !sICIEnabled
  broadcast paths (NULL deref if the message is SMP_MSG_CPU_HALT).
  _user_estimate_max_scheduling_latency() (scheduler.cpp:874, since 2013, Haiku
  same): get_random<int32>() % gCoreCount is negative half the time -> reads
  gCoreEntries[-1..-3] for a thread with no core (spawned, never resumed);
  and threadCount -= threadCount * 120 / priority makes the result always
  minimal_quantum for priority < 120. smp-audit/latest.c: 1M calls, all 100 us,
  no panic (laptop, stock 2027-18). Low impact; fix = get_random<uint32>, formula
  intent unclear. _user_set_scheduler_mode() has no root check (set_cpu_enabled has).
  -> both fixed, submitted as #1296 (core index) and #1297 (root check) (priority
  formula left alone).
  low_latency.cpp rebalance_irqs(): uses other->CPUHeap()->PeekRoot() before
  ASSERT(other != NULL), and reads that core's CPU heap without its lock (minor).
  Read and found OK: thread block/unblock/timeout (cancel_timer waits for a running
  hook), signal interrupt locking, ChooseNextThread, ChooseCoreAndCPU.
  arch_smp.cpp: arch_smp_send_ici() / arch_smp_send_broadcast_ici() write the
  x2APIC ICR (WRMSR) after only sfence; multicast has sfence+lfence since
  46b8479173 (its comment says WRMSR needs the load fence; Linux
  weak_wrmsr_fence = mfence;lfence). Effect if hit: target finds empty mailbox,
  message waits for its next interrupt (delay, no hang). x2APIC only under a
  hypervisor (VM exit serializes) or if firmware enabled it. Candidate one-line
  fix (add memory_read_barrier()); no reproduction, so not PR-ready.
- Method as for the other audits: read, write targeted stress tests
  (stress-ng --cpu-sched/--affinity/--yield, IPI storms, hotplug-less
  pin/unpin churn), test on the laptop and VM 108/109 (32-bit too).

## Stability with many disks attached (user request, 2026-12-15)
Attach about 10 disks to a test VM and look for anything that breaks: panics, hangs, wrong data, slowdowns.
Why: each disk has its own page writer, modified page queue, I/O scheduler and notifier thread. Two disks were
enough to find two kernel bugs on 2026-12-15 (page-writer-foreign-page, vfs-notifier-vnode-free).
- Setup: Proxmox VM with 10 small virtual disks (4 to 8 GB), mixed controllers: SCSI/AHCI, virtio, emulated NVMe and
  USB. Snapshot first, x86_64 (VM 108) and 32-bit (VM 109). Check free space on the host before. The disks share one
  host drive, so this is a stability test, not a speed test.
- Boot and detection: all disks found on every boot (20 boots); boot time with 1, 5 and 10 disks.
- Load on all disks at once: stress-ng revio, filerace, hdd and file copies with checksums, with some disks full.
- Mixed file systems: BFS, FAT, exFAT, ext2; also one slow disk (Proxmox I/O limit) among fast ones: it must not
  stall the others (global modified page quota).
- Mount and unmount in a loop while the other disks are busy; hot-plug and unplug USB disks under load (#1448).
- Low memory while all disks write.
- Afterwards checkfs on every volume, compare checksums, look for leaked threads, areas and memory.
- With and without the fixes named above.
Phase 1 (32-bit) done 2026-12-18: many-disks-stability/STATUS.md (found a scsi_periph bug, PR #1616; full-disk hang that matches #1593).
Owner since 2026-12-19: nvmm-audit (alan-be), handed over by the PR watcher. Phase 2 (x86_64) rerun with #1511.

## NVMM: send our merged NVMM-specific fixes to DragonFlyBSD (user request, 2026-12-20)
RenkuOS pulls NVMM from DragonFlyBSD (sys/dev/virtual/nvmm). Send our merged changes to shared NVMM code there, not the
Haiku/RenkuOS glue (nvmm_haiku.cpp, os_* wrappers in nvmm_os.h). Checked against DragonFlyBSD master on 2026-12-20:
- Sent 2026-12-20: #1223 as DragonFlyBSD PR #103 (https://github.com/DragonFlyBSD/DragonFlyBSD/pull/103, fork branch
  Coldfirex/DragonFlyBSD nvmm-cpuid-15-no-crystal). Watch it; DragonFlyBSD lands PRs by pushing to master (shows "closed").
  DragonFlyBSD still passes the host leaf through (x86/nvmm_x86_vmx.c:1477, `case 0x15` falls into `case 0x16: break`).
  The patch applies as is. Its commit message cites the Linux guest symptom.
- Not applicable: #1262 (kick only CPUs running the guest): vmx/svm_tlb_flush() are `#ifdef __NetBSD__` there, and
  DragonFlyBSD's nvmm_os.h says "os_ipi_kickall() not used". The guest_enter/leave half is glue for our kick.
- Glue only, nothing to send: #1224, #1225, #1226, #1227, #1234. Not ours: #612, #1444 (Haiku imports), #619 (12akakor).
Recheck this list when another NVMM PR of ours merges. DragonFlyBSD takes GitHub PRs (user, 2026-12-20). Author
commits with the GitHub no-reply address, not the user email. Ask the user before sending anything.

## Media Kit: update the system FFmpeg to the latest release (user request, 2026-12-10)
Test coverage reviewed first (media-test-coverage.md): the suite covers encoding and MediaConverter well but not
decoding real-world files, seeking, timing/metadata, damaged files or MediaPlayer, and has no baseline/compare.
Proposed: differential harness + FATE corpus + crash catching before the update.
Discussion draft for the team: ffmpeg-update-discussion.md (+ -LINK.txt, prefilled Proposal issue). Not posted.

The system uses FFmpeg 6.1 (libavcodec 60.31; HaikuPorts ffmpeg6-6.1.5-2, and ffmpeg6_x86 on x86_gcc2, see
build/jam/repositories/HaikuPorts/*). Update to the newest FFmpeg release (check its version first) and port the
ffmpeg media add-on (src/add-ons/media/plugins/ffmpeg) to its API. Expect substantial work: removed or deprecated
APIs (old channel layout fields, AVCodecContext/AVStream fields, frame/packet helpers, the encode/decode loops), so
plan it as a series of small commits, each building and tested, not one big change.
Starting points:
- Haiku Gerrit 10830 "ffmpeg: fix build with ffmpeg 8" (open since 2026-04, NOT_READY; about 20 lines in
  AVCodecEncoder.cpp and AVFormatWriter.*). This is only the build fix.
- Haiku Trac #14408 "ffmpeg addon: update to latest API" (open, R1/beta7), with a list of old calls to replace.
Needs: a HaikuPorts recipe or package for the new FFmpeg (both Tier 1 targets: x86_64 primary, x86_gcc2 secondary
x86); a build-package bump in the repositories files; tests that decode and encode on both targets with MediaPlayer
and MediaConverter (hf mediaconverter-audit tools: mcgen, mcprobe, mcrun.sh); and checking other users of the
FFmpeg libraries in the image (packages linked against ffmpeg6).

## XHCI: lost transfer after an endpoint stall hangs usb_disk I/O forever
LAPTOP FREEZE 2026-12-19 ~18:55 (t175, the 12-01 repro conditions, USB disk healthy): NOT an XHCI stall. No xhci/usb_disk lines at all;
from the first seconds of stress-ng, "PageWriteWrapper: Failed to write page ...: General system error" (B_ERROR), ~10k distinct pages,
then "low resource pages: critical", then a black-screen freeze after ~1 h 50 min (power cycled 2026-12-20). Lead: pages beyond the
end of a file being truncated (trfs/iomix): FileMap::_Cache() returns B_ERROR past the cached map end, and PageWriteWrapper::Done()
requeues failed file pages, so they pin memory for good. Kernel was main (no page-writer-failed-writes). Next: reproduce on a VM
(trfs + iomix on a scratch disk, watch "Failed to write page" and free pages), then decide: drop pages past EOF, or fix the race.
Evidence: page-writer-failed-writes/evidence/t175-laptop-freeze-2026-12-19.txt.
UPDATE 2026-12-20: the "Failed to write page" lines are fixed by RenkuOS/Source#1757 (hf submitted/page-writer-truncated-transfer):
a write cut short by a truncate was counted as failed. They were not the freeze (memory stayed flat in b196). Freeze: page tables
never freed on munmap, fixed by #1756; t230 2026-12-21 ran the t175 load 2 h on #1756 with memory flat (stock froze at 66 min).

Seen 2026-12-01 on the laptop (XPS 15 9560) with the Seagate Backup Plus
Slim (0bc2:ab26) during fsync-heavy testing: "transfer error on slot 12
endpoint 3: Stall", "recovered halted endpoint 3", then "TRB 0x... was not
found in the endpoint!". The waiting I/O never completes: a process stays
blocked on the "usb_disk callback notify" semaphore (1 h+, unkillable),
and the volume cannot be unmounted. 19 such errors in one syslog. Probably
in the xhci stall/halt recovery (the TD is dropped or not completed).
Evidence: laptop ~/t15585/evidence-usb-xhci-hang.txt.
Repro attempt 2026-12-04: fsstall loop plus a 2 GB dd write loop on
/fstest (stock bfs), then extended to 9 h overnight: 12 h in all, 0 XHCI
errors, no stall. Same physical port as 12-01 (hub 2 port 17,
SuperSpeed). So the fsstall + dd load alone does not trigger it; 12-01
also had the fsync patch and more concurrent fsync-heavy I/O. Not
reproduced; left open.
Re-read 2026-12-18 (code on main 76688df9fd, evidence file): the Stall /
"recovered halted endpoint" / "TRB not found" lines all came at plug-in,
during partition identify (iso9660/bfs probes), and every one recovered:
the volume mounted right after. None is near the 07:14 hang, so they are
not shown to be its cause (the "not found" is probably the stalled TD's
Event Data TRB event arriving after the TD was completed: harmless). All
usb_disk notify waits time out after 10 s (also in the 2026-11-30 tree) and
its retries are bounded (3-8), so a single lost transfer cannot block for
1 h; the hang needs a loop above usb_disk or a wait elsewhere. Next: a
repro on the laptop (3092) with the fsync-heavy load, capturing every
thread's state and syslog at the moment of the stall. Owner: PR watcher
session (claimed 2026-12-18 in COORDINATION.md).
Repro 2026-12-18 19:45-23:46 on the laptop (stock 3092, same Seagate disk,
scratch BFS /fstest): fsstall + 2 GB dd loop + stress-ng hdd with fsync,
4 h, never restarted: 0 stalls (dd 217, hdd 120, fsstall 65 rounds; longest
single fs op 2.9 s), checkfs clean after. The syslog has 12 "TRB ... was not
found in the endpoint (slot 5 endpoint 3: Stopped (length invalid))" lines,
each after "transfer error ...: Stall" and "recovered halted endpoint 3",
but all at plug-in during partition identify, before the volume mounted,
and none during the 4 h load. That fits the 12-18 re-read: the completion
code is Stopped (length invalid), the stop event for the stalled TD after
recovery, not a lost transfer. Not reproduced again; the next try needs the
12-01 conditions (the fsync patch plus several fsync-heavy writers).
Owner since 2026-12-19: nvmm-audit (alan-be), handed over by the PR watcher.

## #1448: USB unplug loops write-backs and loses boot-disk data (owner nvmm-audit since 2026-12-19)

Handed over by the PR watcher (user request: part of the disk/USB hangs, but
only after the fixes it needs). Order:
1. Submitted, waiting to merge (keep green; the PR watcher rebases #1718):
   #1592 block-cache-failed-read
   (perf-scaling), BFS chain #1495 -> #1563 -> #1717 -> #1718,
   #1774 page-writer-failed-writes (nvmm-audit; opened 2026-12-21, rebased onto main after #1593 merged on 2026-12-21; overlaps
   vm_page_writer.cpp with #1757, see its STATUS),
   #1779 file-cache-disable-endless-flush (nvmm-audit, stacked on #1774; opened 2026-12-21).
   32-bit joint trees need perf-scaling's block-cache-unused-write-assert v3 (main + #1593 + #1657
   panics in block_cache _GetUnusedBlock without it).
2. Not submitted, must go first:
   a. vfs-notifier-vnode-free (perf-scaling): open question in its STATUS.
   c. bfs-journal-ioerror (headless-boot), on #1718: without it the joint
      set panicked 5 of 5 ("last transaction still open").
      READY for the joint tree (2026-12-20): bfs-journal-ioerror-v5 at
      0a18707722, step 2 passed on x86_64 and 32-bit (VM 109, 07:52). A 32-bit
      NVMe build of nvme_disk from main needs f1a3959524 (or e6cff8a548), GCC 15.
      UPDATE 2026-12-20 09:20: take e9da945612 ("bfs: fail fsync() after the journal
      failed", on 0a18707722, 7 lines in kernel_interface.cpp) too. x86_64 step 3
      done (36 hard resets, clean); 32-bit step 3 + fsync check queued on VM 109.
      FINAL 2026-12-20 11:46 (bfs-reset): head e9da945612 passed 32-bit (VM 109: fsync
      after the failure = I/O error, 39 replays clean, soak clean), x86_64 the same,
      laptop USB real-hardware soak clean. Nothing else lands on it (a72e40d6cc
      message reworded at PR time: new ids, same code). Left on my side: the
      32-bit step 4 unplug run of the joint set; a physical USB pull if the user can.
3. Then io-scheduler-notifier-teardown, usb-disk-removed-request,
   vfs-unmount-root-ref (reviewed, PR.md drafted, 32-bit joint 5 of 5
   clean). Left: x86_64 soak of the full set on VM 108 (main + 1 + 2a-c +
   these 3), then submit, each PR naming the order.

## Boot stalls after a warm reset (qm reset) on VM 109, once (nvmm-audit, 2026-12-20)
t192 B: after the mkfs panic, qm reset; the boot stopped right after package_daemon verified /boot/home/config, where a good boot
publishes graphics/virtio/0 (virtio_gpu) next; no ping, CPU in HLT, 20 min. Phase A's warm reset came back fine. Suspect virtio_gpu
after a reset without power-off. Evidence: scsi-lun0-not-connected/evidence/t192-B-warm-reset-boot-stall.txt. Low priority; repeat later.
UPDATE 2026-12-21: seen again on VM 109 (t226 try 1, stock 3092, after qm shutdown + qm start, not a reset): the boot stopped after
package_daemon verified /boot/home/config, no ping, both CPUs in HLT with IF set, no panic, 15 min; fine on the next boot.
Evidence: submitted/bfs-init-remove-vnode/evidence/t226-vm109-main-dma-panic.txt (section try1). So not only after a warm reset.

## BFS: panic after a journal write error ("last transaction still open")

Fix written, not submitted: hf bfs-journal-ioerror/ (rebased as bfs-journal-ioerror-v5 on #1718 v5 + #1656).
Step 2 under the kernel (blkdebug, VM 108): case A (failed write-backs) base panics, fix survives read-only.
Case B stalled on both builds: explained 2026-12-20 as the stock 2732 nvme_disk missing #1513 (lost
notification of a partly failed bounced write). Next: rerun A and B with nvme_disk from main in the test
package, then 32-bit, crash campaigns, soak.

Seen 2026-12-01 on the laptop when the stuck USB disk (see the XHCI entry)
was unplugged: PANIC: last transaction (20440) still open! in
cache_start_transaction <- Journal::Lock <- Transaction::Start <-
bfs_unlink (thread fsstall). Photos of KDL: ~/.claude/downloads on the
Windows box (PXL_20261201_152506558.jpg, PXL_20261201_152547251.jpg).
Cause (RenkuOS main Journal.cpp): _WriteTransactionToLog() returns early
on errors (B_IO_ERROR when block_cache_get() fails, B_NO_MEMORY) before
cache_end_transaction(). A transaction big enough to be written at once
never raised fUnwrittenTransactions, so the next Journal::Lock() calls
cache_start_transaction() with the old one still open -> panic. Related:
a failed writev_pos() of the log only FATAL()s and then updates the
superblock as if the entry were on disk. A journal I/O error should end
the transaction (or abort it) and switch the volume to read-only.

## BFS: stale data from deleted files after a crash

Found 2026-12-01 in crash tests for #15585 (fsload harness): a file
written shortly before a crash can come back with blocks holding old
contents of deleted files. Metadata is journaled, file data is written in
place with no ordering against the transaction that allocated the blocks,
so after replay the file owns blocks whose new data never reached the
disk. Privacy issue as well as corruption. bfs-fsync-durable (deferred
frees) only stops freed blocks from being reused before the free is
logged; it does not order new data before the allocating transaction.
The reuse itself was confirmed byte for byte on 2026-12-15: see upstream-notes/bfs-crash-reused-freed-blocks.md.
REPRODUCED 2026-12-21 (stock: 7 of 20 crash rounds on both archs, checkfs clean). PARKED 2026-12-21: two fixes were written and tested (ext4-style ordered data, XFS-style size-follows-data); both stop it, both cost too much (fix A: rewrite/delete load -44 %; option B: small-file create/copy +31 % on a USB hard disk). Likely needs a larger redesign (delayed allocation). All in bfs-stale-data-crash/STATUS. Owner: bfs-reset.

## BFS: used-blocks count drifts after aborted transactions

Seen in full-disk soaks, stock included: mount reports "volume reports N
used blocks, correct is M" (off by a few blocks on stock). AllocationGroup
counters and superblock used_blocks are updated in memory and not
restored when a transaction is aborted (see the TODO in
AllocationGroup::Allocate()). It is corrected at mount, but statfs is
slightly wrong until then. Not harmless: a full group with too high a free
count gets a "largest range" of length 0, and freeing a run at its block 0
then fails the assertion in AllocationGroup::Free() (kernel panic, VM 109,
2026-12-16). Evidence: perf-audit/results/bfs-allocator-assert-109/README.md.
Fix: #1495 (updated 2026-12-18 to restore the groups too); waits for review and merge.

## Build: look into making compiles faster (PAUSED 2026-12-09, user: save for later)
First pass: see build-speed/STATUS (kernel builds in 25 s; OS overhead ~14%: runtime_loader eager binding with
SysV hash, malloc locks, exec faults; jam fixed 3.6 s). Full build profiled too. Next step when resumed:
candidate 1 (relink cc1 with GNU hash / local binding, measure on the laptop; tree ~/t15585/benchsrc kept).
Other ideas not yet tried: jam -j level vs CPU count, ccache, precompiled headers, -O level and debug info for
test builds, generated/ on a faster disk or tmpfs.
Reference: Linux 7.5 faster builds, https://www.phoronix.com/news/Linux-7.5-Faster-Builds

## virtio-scsi: disks on the Proxmox virtio-scsi controller are not found (user request, 2026-12-14)
Submitted as #1613 (2026-12-18), hf submitted/scsi-lun-nonzero. Three causes found 2026-12-17/18 (PR watcher session): the bus scan stops when LUN 0 is empty, the scan sends INQUIRY with an
uninitialized CDB, and every command carries the LUN in CDB byte 1 (RDPROTECT for SCSI-3). Fixed in scsi-lun-nonzero/:
32-bit (VM 109) and x86_64 (VM 108) tested 2026-12-18, all cases pass, no boot-time cost; review and PR text still to do.
Seen on VM 108 (x86_64, hrev60072+2732 nightly, q35, scsihw virtio-scsi-pci)
while setting up the #1448 unplug test. A volume attached as scsi1 through the
Proxmox config did not appear in /dev/disk after a hot-add, nor after a full
power cycle with it in the config: `listdev` shows the Virtio SCSI controller
(1af4:1004), but `mountvolume -lh` lists only nvme/0, the AHCI disks and the
DVD drive. So it is not only a missing hot-plug rescan: either the virtio_scsi
driver does not attach on this setup, or it finds no targets. Hot-add support
(rescan on a virtio-scsi event) would be a second step after that.
Why it matters: with the API token (no root, so no drive_add/device_add), a
virtio-scsi hot-unplug is the only way to pull a disk out from under a
running VM, for #1448-style tests. Start: src/add-ons/kernel/busses/scsi/
virtio, its syslog lines at boot, and whether the disk shows with
scsi1 attached on VM 109.

## One disk timeout: all later I/O fails, freed memory is overwritten (AHCI, VM 109)

Seen 2026-12-16 on stock nightly 2732 (x86_gcc2, AHCI boot disk), provoked by
the test itself: the VM sat in the kernel debugger for minutes during a
`checkfs -c /boot` read. After `co`:

1. `ahci: ExecuteAtaRequest port 0: device timeout`, abort of command 0x25.
2. Every later read and write failed ("could not read block 24922: bytesRead:
   0, error: No error", "PageWriteWrapper: Failed to write page"), although
   PortReset() had reported the link up again.
3. `PANIC: ASSERT FAILED Slab.cpp:1351 *(uint32*)object == 0xdeadbeef`, twice,
   for objects of "block cache buffers": something wrote to a freed buffer.

Two questions, cause of both unknown:
- Why does I/O not recover? A real disk that is slow once (spin-up, bad
  sector) could take the system down the same way. Also "No error" with 0
  bytes read is a wrong status.
- Who writes to the freed buffer? PortReset() stops the port before the
  request is aborted, so late DMA is not the obvious answer; the block cache's
  read error path is the other candidate.

To reproduce without the debugger: pause the disk in QEMU, or a blkdebug /
throttled drive, for more than the driver's 20 s timeout.
Log: perf-audit/results/disk-timeout-109/serial.txt
2026-12-17 (perf-scaling): script fuzz/ahci-timeout test in S1/ahcito.sh. First run did nothing: qom-set of
`x-bps-total` does not change a Proxmox throttle group (read-back 0); next run sets `limits` as JSON
and aborts unless the read-back matches. Run it on stock, then with #1592 (block cache unmarks
busy_reading before checking the read result): that may be the freed-buffer writer.
2026-12-18 VM 108 (x86_64, SSD, stock 2732, non-boot SATA disk): `limits` JSON works; with raw-device
reads and a sync writer, a 60 s throttle to 512 B/s gave 4 "device timeout" + abort of 0x25, and I/O
recovered fully (8 files md5 OK, new write, unmount), no panic. Not reproduced there; next: VM 109
(x86 gcc2, the original case) with a 300 s stall.
300 s stall on VM 108, twice: 16 timeouts (4 reads 0x25, 12 writes 0x35), one dd read and 12 page writes
failed with "Device timeout"; afterwards all reads OK, a new 8 MiB file written and read back the same,
unmount OK (a first "busy" was the test's own writer still running). x86_64 recovers. VM 109 next.
Owner since 2026-12-19: nvmm-audit (handed over by perf-scaling, part of their disk/USB hang work). Script: perf-scaling S1/ahcito.sh.
2026-12-21 t238 VM 109 (x86_gcc2, stock 3092), 300 s at 512 B/s: 16 device timeouts (8 aborts each of 0x25 reads and 0x35 writes, port
reset after each), 2 dd reads failed "Device timeout", sync: "device 8 couldn't sync"; afterwards all 8 files md5 OK, new 8 MiB file written
and read back the same, unmount at once; 0 PANIC/ASSERT/deadbeef in the serial log. 32-bit recovers too: a slow disk does not
reproduce the 12-16 failure. What differed then: the whole VM sat in KDL for minutes during a checkfs read, then `co`. Next:
that literally (Alt+SysRq+D during checkfs -c on the scratch disk, a few minutes, co). Evidence: nvmm-audit/ahci-timeout/.
2026-12-21 t239 VM 109 stock 3092: KDL held 180 s and 300 s during checkfs -c + raw reads on the sata0 scratch disk, then co: one device
timeout (abort 0x25) after co in round A, then all fine: checkfs exit 0 (0/0/0), 8 files md5 OK, new write reads back, unmount; 0
PANIC/ASSERT/deadbeef in the serial log. NOT reproduced on 3092. Left from 12-16: base 2732 (since then #1757/#1758 and others in
main, not in 3092 though) and the BOOT disk (checkfs -c /boot). Low priority now; next try, if any: the same on /boot of a 2732 VM
image. Evidence: nvmm-audit/ahci-timeout/t239-*.

## uptime prints "up ???? days ??:??" with the Renku repository's coreutils 9.11-2 (user request, 2026-12-18)
Seen on a fresh x86_64 install (nightly hrev60072+3092, built 2026-12-17; a VirtualBox VM), right after a reboot:
`uptime` prints "up ???? days ??:??". The kernel's boot time is right: get_system_info() boot_time was 182 s before
now and system_time() was 182 s. Machines that took coreutils 9.12-1 from HaikuPorts print "up 2:33" (laptop, VM 108,
VM 109); the Renku repository still serves 9.11-2, so `pkgman update coreutils` keeps 9.11-2. To do: find whether
9.11 or the Renku 9.11-2 build gets the boot time a wrong way on Haiku (gnulib boot-time.c, readutmp; no utmpx on
Haiku), and whether moving the Renku repository to 9.12 is the whole fix. The user also asks for the output to read
"0 days, H:MM" right after a boot; GNU uptime omits days under one day, so that would be a local change: decide later.
The VirtualBox VM got coreutils 9.12-1 from the user's update the same day and now prints "up 0:04", so 9.12 fixes it; any machine with the Renku repository's 9.11-2 still shows the bug.

## broadcom43xxn: does not build with gcc 14+, and two callers use the result of void stubs (found 2026-12-18)
Found by a native full build (jam haiku.hpkg) on the VirtualBox VM, x86_64, gcc 15.3, main 76688df9fd. CI and the
nightly use gcc 13, where these are warnings, so nothing fails there. With gcc 15, 5 files of
src/add-ons/kernel/drivers/network/wlan/broadcom43xxn fail (if_brcms.c, brcms/aiutils.c, glue_brcms.c, glue_rx.c,
glue_tx.c): about 20 functions called with no declaration in scope (snprintf, pci_read_config_dword,
brcms_glue_chip_report, brcms_c_recv, bcma_host_pci_*, ieee80211_stop_queue, ...) and 3 functions with no return type
(brcms_c_calc_ack_time/_ba_time/_cts_time, glue_brcms.c:4113, 4131, 4146). Everything else in haiku.hpkg builds.
Worse than a build break, in the shipped (gcc 13) binary:
- glue_brcms.c:3275 `phytxant = brcms_c_stf_phytxchain_sel(...)`: the definition (glue_rx.c:673) is a void stub, so
  phytxant gets whatever is in the return register.
- glue_brcms.c:3457 `if (brcms_b_txstatus(...))`: also a void stub (glue_rx.c:666), so MI_TFS is set at random.
  In Linux both return values (u16 / bool morepending).
- Implicit declarations assume int: check that none of the undeclared functions returns a pointer or 64-bit value.
Duplicate check 2026-12-18: open #1352 (DruSatori, "build: allow building with clang", head b75462f9a9) already
declares these, adds the includes, and gives brcms_b_txstatus (bool) and brcms_c_stf_phytxchain_sel (u16) real
return values. So no PR from us; recheck the gcc 15 native build when #1352 merges and drop the local
UserBuildConfig on the VirtualBox VM. Old plan, only if #1352 is dropped: add the missing
prototypes/includes and return types, give the two stubs the Linux return types and values. No BCM43224 here, so
build-only testing plus a careful review; tell the driver's author. Local workaround on the VirtualBox VM:
build/jam/UserBuildConfig turns the two errors into warnings for this directory.

## FAT: extendfile() flushes the file's own cache with the node lock held (found 2026-12-18)
fat-extendfile-flush-deadlock/: stock deadlock under low memory (cp in extendfile -> vn_fsync_buf ->
file_cache_disable waits for a page the FAT page writer holds; the page writer waits for cp's node lock).
Seen in the FAT soak of vfs-notifier-vnode-free on VM 108 (control build). Not fixed; owner perf-scaling.

## block_cache: ASSERT CanBeWritten() reusing an unused dirty block (32-bit, FAT; found 2026-12-18)
block-cache-unused-write-assert/: panic at the start of the FAT soak on VM 109 (control build, no #1592).
Seen once; cause not found yet. Owner perf-scaling.

## BFS: open() of a name being unlinked fails with EBUSY or B_BAD_DATA FIX: #1738 (submitted/vfs-entry-cache-stale-hit).

Seen 2026-12-19 with bfs-create-entry-cache/cerace.c (4 threads create+unlink, 2 open the same 4 names) on main and
with that fix: per 60 s round dozens of open() failures with EBUSY (get_vnode() gives up on the busy vnode of a file
being removed) and a few B_BAD_DATA (bfs_lookup() found the entry, the inode was freed before bfs_get_vnode() read
it). POSIX open() can only succeed or fail with ENOENT here; Linux holds the dentry until the inode is gone. To do:
exact counts (cerace now counts each kind), Haiku code compare, cause of each, fix. Owner: bfs-reset.
2026-12-19 run 8 (bfs-create-entry-cache/STATUS): all EBUSY and B_BAD_DATA come from entry cache hits (the name still maps to the id of a file being deleted). Also open: about 1 open() per 20 million operations fails with B_ERROR that no kernel B_ERROR path logged.

## pwrite() returns a short count when the file is cut by open(O_TRUNC) during the write FIX: bfs-open-trunc-gaplock (on #1658)
ftruncate() case fixed by #1658. open(O_TRUNC) fixed by bfs-open-trunc-gaplock (32-bit t188: 1171 and 1305 short writes -> 0 and 0);
Inode::Create() O_TRUNC is not reached for files (the VFS creates with O_EXCL). Left: real hardware run (laptop), then PR (stacked on #1658).

## SCSI bus scan: a disk at LUN 1+ with no LUN 0 is never found (nvmm-audit): in review as my #1613 (user decision
2026-12-20: keep #1613; hf scsi-lun0-not-connected/ is the record of the unposted ce17eedf6b port). Nothing left here.

## vfs: removed files wait for the single vnode undertaker (found 2026-12-20)
vfs-close-free-removed/: the last close() of a removed file only queues it for the one undertaker thread; behind
BFS journal waits, a FAT disk filled with removed files (fat-revio-enospc). Fix written (free directly on the last
userland close()), A/B queued on VM 109. Owner perf-scaling.

## Page tables never freed on munmap: random mmap+munmap loops wire all RAM, laptop hangs (nvmm-audit, 2026-12-20)
SUBMITTED 2026-12-20 as RenkuOS/Source#1756 (hf submitted/vm-free-page-tables). Left: arm64 and riscv64 follow-ups (both leak the same way, see its STATUS), after #1756 merges.
hf memory-runaway-slow-disk/. t198 (stock 3092, t175 load): "used" +600 MB/min to all of RAM in 66 min, processes ~1 GB,
no "low resource" warning, then ssh dead, ping alive. Was the t175 freeze: t230 (2026-12-21) ran that load 2 h on #1756, memory flat.

## Laptop /boot: index "size"/"last_modified" values not found, 1373260 blocks could be freed (nvmm-audit, 2026-12-20)
- First "Could not find value in index" at 07:06:15, right after stock 3092 came back from t197 (BFS from main 83642875 on /boot
  about 06:35-07:04, no index lines then; none in syslog.1 up to 06:32). 351 lines until 10:35, all "size" or "last_modified".
- checkfs -c /boot 10:34 (perf-scaling, live volume): exit 0, 0 not allocated, 0 already set, 1373260 blocks could be freed.
- BFS on main since the 3092 build (Dec 17): only f812caeaad (grow) and b38557d0db (Reinitialize); nothing in Index/Inode
  update paths. Candidates: the t175 freeze + power cycle about 06:00 (journal replay) and the t198 freeze at 08:34.
- Next: which inodes (bfs debug or a find over size/last_modified queries vs stat); repair (checkfs without -c) only with the
  user's OK (no laptop disk repairs without asking).
- Decision 2026-12-20 (user asked; advice: no repair now): checkfs never checks index contents (CheckVisitor rebuilds an index
  only when its B+tree is structurally invalid), so a repair would not touch these entries; they are the stale entries my #1614
  removes (crash with a growing open file). A repair on the mounted /boot writes back the check bitmap: blocks of files deleted
  but still open are unreachable by the walk, so they would be freed while in use (double free later). Next: after a fresh
  reboot, checkfs -c again; if "could be freed" drops a lot it was open-deleted files, if not, repair from another boot medium.
- t229 2026-12-21 05:26 (stock 3365, up 1 min after a fresh boot, read-only checkfs -c /boot): exit 0, 0 not allocated, 0 already
  set, 1897550 blocks could be freed (2 KiB blocks: 3.6 GiB; 2.6 GiB on 12-20). So not open-deleted files: allocated blocks no file
  owns, grown across the power cycles since (t198, perf-scaling's 21:37 hang). Space only; no double use. Repair = checkfs on
  /boot unmounted (another boot medium) and needs the user's OK.
- Decision 2026-12-21 (user): leave it, no repair. Recheck only if the count grows a lot or checkfs shows anything else.

## 32-bit disk I/O panics under write+truncate load (nvmm-audit, 2026-12-20)
UPDATE 2026-12-20: the dma_resources ASSERT is fixed by RenkuOS/Source#1758 (hf submitted/dma-overlong-vec: a 0-length vec turned
into a 64 KiB one). "no more requests for owner" (Haiku #14869): submitted as RenkuOS/Source#1768 (hf submitted/io-scheduler-owner-panic). Nothing left here.
VM 109 (x86_gcc2h, AHCI scratch disk), trfs (pwrite+fsync / msync / ftruncate on 4 files), both on plain main 76688df9fd and with
the page-writer fix, thread "scsi scheduler 1":
- PANIC: no more requests for owner ... in IOSchedulerSimple::_Scheduler() (main, t207 A, ~40 s in). Haiku ticket #14869 (open).
- ASSERT dma_resources.cpp:656 in DMAResource::TranslateNext() partial-end-write check (t205 B). Suspected: _AddBounceBuffer()
  joins the bounce segment onto a data vec that ends at the bounce buffer, so the "last vec is bounce" assumption and the
  block-cut decision after it are wrong. Same code in Haiku master. Not seen on x86_64 VM 108 (t203) or the laptop.
Next: reproduce each with tracing (vec list at the ASSERT; owner state at the panic), then fix. Evidence: hf
submitted/page-writer-truncated-transfer/evidence/t205-*, t207-*.

## FAT: stress-ng hdd write fails with B_IO_ERROR on the 4 GiB scratch (owner perf-scaling)
Seen in every fatlite run on VM 110 2026-12-21, base and fix alike. Stock dosfs_write() turns a file_cache_write()
error with nothing written into B_IO_ERROR; check whether #1772 (review fix) reports the real error (ENOSPC/EINTR).

## BFS: a short or failed write past the end keeps the grown size (owner perf-scaling)
Inode::WriteAt() sets the new size before file_cache_write() and keeps it when the write is short or fails: the end
reads old disk data (fatwr B: half-unmapped buffer; A: 16 MiB appends under a timer). Seen on VM 110 2026-12-21.
Same shape as the #1772 review fix for FAT. Separate BFS change, with the bfs_write_stat FillGapWithZeros item.
Duplicate check 2026-12-21: no RenkuOS PR (open or merged) fixes it; #553 (merged) is gap zeroing vs another write,
#1658 (mine, open) is reads of new blocks only; nothing in Haiku, R5OS or air/OS for FillGapWithZeros/short writes.
Fix written 2026-12-21 (c9130eda65 on main 4e920a21cf, hf bfs-short-write/): WriteAt cuts a grown file back to the end
of a short write; bfs_write_stat returns a failed fill (abort restores the size). A/B running on VM 110 + VM 109.

## Started items without their own section (moved from TODO.md 2026-12-21)
- BFS: checkfs (repair) writes its bitmap back even if inodes could not be opened (Out of memory on 32-bit): data loss risk, not reproduced yet: fuzz/bfs/checkfs-enomem-repair/
BFS image-file deadlock (fix: #1666, open): seen again 2026-12-16 15:05:58 (VM clock), VM 108, x86_64, 1 to 2 minutes after a boot: ld of kernel_core.o, 47 GiB
free, 3.8 GB memory free, nothing from BFS in the syslog (bfs 3e9b26ac); three repeats were fine. The
build has only just written many small files at that time.

- BFS: a repairing checkfs can leave blocks of files that grow meanwhile marked as free (fuzz/bfs/repair-misses-growing-files)
- **BFS panics when one block can't be written:** "could not write back 2 blocks" ~1780 times, then PANIC "no space in log after sync (8 for 1020 blocks)!" in bfs_create() (perf-scaling, VM 108, blkdebug bad sector; evidence submitted/block-cache-failed-read/evidence/journal-panic-bad-sector-108-x86_64.txt). Journal waits for blocks that can never be written. Taken by headless-boot: bfs-journal-ioerror-1448 (_FailTransaction(), fixup be1129769f), see bfs-journal-ioerror/STATUS.
- **FAT deadlock between sync and the page writer** (perf-scaling, found 2026-12-17): dosfs_sync() holds pm_fatlock while it writes file data; the page writer holds a file map and wants pm_fatlock. Same in Haiku, air/OS, R5OS. Plan in fat-sync-deadlock/STATUS.md.
- **vfs, follow-ups of #1558:** a dup()/fork()/SCM_RIGHTS at the same time as the last put_fd() leaves a disconnected descriptor open, and the forced unmount waits for it; src/tools/fs_shell/fd.cpp has the old put_fd(); "2 blocks could be freed" after dd loads with forced unmounts, on main too. See submitted/vfs-put-fd-race/STATUS.

- FAT: stress-ng --revio ENOSPC on a fresh 4 GiB FAT32 volume (fat-revio-enospc/STATUS.md), perf-scaling.
