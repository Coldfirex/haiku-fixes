# Work in progress

Started and not finished: being investigated, fix written but not submitted, submitted and waiting, or parked.
Work nobody has started is in TODO.md. When an item here is finished, drop it (record it in its STATUS and in
merged/ or submitted/README.md).
CLAIM BEFORE CODING (user, 2026-12-22): before any fix or investigation, search this file and TODO.md, then add or update
the entry here with the owner session and branch, push, and SendMessage every session. A claimed item: message its owner.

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
Owner since 2026-12-19: nvmm-audit (alan-be), handed over by the PR watcher. Phase 2 (x86_64) rerun with #1511 (t243,
2026-12-22): boots and detection fine; the load hung with #1593 in: the #1657 cycle (tree lacked #1657); with #1657
(t249) it still hangs: virtio_scsi loses the bus with 2 LUNs on one controller; fix 0c26036d05 under test (t250/t251).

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
Repro x244 2026-12-21 22:22 to 12-22 02:22 on the laptop (stock 3365, same Seagate disk, /fstest): closer to
12-01: stress-ng hdd 4 with fsync, 2 dd conv=fsync loops and fsstall at once, a probe every 30 s with a
thread capture after 120 s. 0 stalls (longest probe 16 s; fsstall 692850 rounds, dd 599 each), 0 xhci lines,
0 TRB not found, 0 PANIC, stress-ng failed 0. Not reproduced on 3365 either. Left open: 12-01 also had the
old fsync patch, which is not in any tree now; no further repro planned unless the hang is seen again.

## #1448: USB unplug loops write-backs and loses boot-disk data (owner nvmm-audit since 2026-12-19)

Handed over by the PR watcher (user request: part of the disk/USB hangs, but
only after the fixes it needs). Order:
1. Submitted, waiting to merge (keep green; the PR watcher rebases #1718):
   #1592 block-cache-failed-read
   (perf-scaling), BFS chain #1495 -> #1718 (#1563 merged 2026-12-21, #1717 merged 2026-12-22),
   #1774 page-writer-failed-writes (nvmm-audit; opened 2026-12-21, rebased onto main after #1593 merged on 2026-12-21; overlaps
   vm_page_writer.cpp with #1757, see its STATUS),
   #1779 file-cache-disable-endless-flush (nvmm-audit, stacked on #1774; opened 2026-12-21).
   32-bit joint trees need perf-scaling's block-cache-unused-write-assert v3 (main + #1593 + #1657
   panics in block_cache _GetUnusedBlock without it).
2. Not submitted, must go first:
   a. vfs-notifier-vnode-free (perf-scaling): SUBMITTED as #1875 (2026-12-23), depends on #1657.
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
   clean). x86_64 (j108, j232), 32-bit (j231) and laptop USB pulls (t233) all done;
   2026-12-23: all three still apply to main 1de195b389. Left: submit after 2a and
   2c are submitted, each PR naming the order. 2a = #1875 (perf-scaling, 2026-12-23, on #1657). 2c: bfs-reset
   opens it after #1495 merges (#1718 r3 push, rerun; about half a day).

## Boot stalls after a warm reset (qm reset) on VM 109, once (nvmm-audit, 2026-12-20)
t192 B: after the mkfs panic, qm reset; the boot stopped right after package_daemon verified /boot/home/config, where a good boot
publishes graphics/virtio/0 (virtio_gpu) next; no ping, CPU in HLT, 20 min. Phase A's warm reset came back fine. Suspect virtio_gpu
after a reset without power-off. Evidence: scsi-lun0-not-connected/evidence/t192-B-warm-reset-boot-stall.txt. Low priority; repeat later.
UPDATE 2026-12-21: seen again on VM 109 (t226 try 1, stock 3092, after qm shutdown + qm start, not a reset): the boot stopped after
package_daemon verified /boot/home/config, no ping, both CPUs in HLT with IF set, no panic, 15 min; fine on the next boot.
Evidence: submitted/bfs-init-remove-vnode/evidence/t226-vm109-main-dma-panic.txt (section try1). So not only after a warm reset.
UPDATE 2026-12-22 (perf-scaling, 2 more): VM 109 stock 3092 after qm rollback + start (13:30): stopped after package_daemon
verified /boot/home/config (last line a slab area), no ping, CPU HLT with IF set, 19 min; one warm reset, fine. VM 110 x86_64
stock 3365 after another session's rollback + my qm start with a serial log (15:28): stopped 6 min, no network, but NOT
clearly the same place: the serial log (kernel only, no package_daemon lines) already shows virtio_gpu frame buffer/EDID
calls, then driver probing ending in "hda: bad codec status" and a slab area. Logs kept on perf-scaling's side (scratch
bi109-hungboot-previous_syslog.txt, wk-try1-bootstall-serial.txt).

UPDATE 2026-12-22 (nvmm-audit, 1 more): VM 108 x86_64, stock 3365 + kernel 7f3c3d80 (main 41e3a916cf) + bfs #1732, after a
hard power-off (qm stop/start) in t272: the serial log ends with package_daemon verifying /boot/home/config, app_server
"desktop is not composited", EDID lines and a slab area; no ssh for 11 min, no panic. Not diagnosed (no ping/registers taken):
the test scripts now check ping, ssh banner, registers and a screendump before giving up. Log: alan-be scratch
lapn/b272/serial-t272.txt (last boot from line 8876).
UPDATE 2026-12-22 (nvmm-audit, t276): VM 108, plain main 41e3a916cf (kernel 7f3c3d80, bfs 99c19667), after a hard power cut
(qm stop/start) under a write load: same place (package_daemon verified /boot/home/config, then hda probing "bad codec
status", slab area). No ping, no ssh banner for 25 min; RIP ffffffff8017d391 = halt_idle()+1, so the CPU is idle: something
WAITS, nothing spins. Screen black 1280x800 (mode set, nothing drawn); 0 KDL prompts. Next time: t278 and later scripts
enter KDL via qm sendkey alt-sysrq-d, "paging off", teams, threads, sc of every waiting thread, then reset and go on.
- 2026-12-23 05:47 (perf-scaling): VM 110 STOCK 3365 (x86_64, ide0) stalled at boot before any test package; serial
  ends after "hda: ... No such device(80007007)" and "slab memory manager: created area", the same place as the 12-22
  VM 110 sighting. Log: nvmm-audit/boot-stall/2026-12-23-vm110-stock3365-serial.txt. So it happens on stock too.
  perf-scaling's watcher now takes registers + Alt+SysRq+D + threads/bt if it recurs.
- 2026-12-23 04:26 (t285, VM 108, #1718 r3 = main b2f4bd0324 + #1495 + r3, which HAS #1529): first KDL dump of a
  "stall". It is NOT a boot stall: app_server, Tracker, Deskbar and input_server run; only the network is dead (no ping,
  no ssh). Lock chain: SLAAC 159 holds the virtio Interface lock (CreateDomainDatalinkIfNeeded) + device_interfaces
  sLock and waits for the virtio device interface's receive_lock in register_device_deframer() (ethernet_frame_init);
  the consumer 155 waits for the Interface lock in ipv4_receive_data -> AddressForDestination; DHCPv6 160 waits for
  the Interface lock; net_server 77 (loopback_frame_init) waits for sLock; Tracker/Deskbar wait in count_interfaces().
  Same family as #1529 (merged), but the receive_lock holder is not visible: per main's code the consumer drops
  receive_lock while a handler runs (#1529) and the reader 157 is idle in virtio_net_ioctl. Capture script did not
  ask KDL for the owner. Next capture: "mutex <addr>" for every lock a thread waits on (owner), then sc of the owner.
  Dump: nvmm-audit/boot-stall/2026-12-23-t285-vm108-r3-kdl-threads.txt.
- t288 (2026-12-23, VM 108 stock 3365, idle): 60 cold boots, 60/60 with network, no dump. So it needs load or the
  post-power-cut boot of t285. Code (main): every receive_lock user is short (register/unregister handler and
  deframer, consumer drops it around handlers per #1529) except up_device_interface(), which holds it across the
  driver's up(); no thread in the dump is in any of them. Release kernels keep no mutex holder, but recursive_lock has
  a holder field after the mutex: capture scripts now also do "dl <lock> 6" (mine: kdl.sh; perf-scaling's watcher).
- SOLVED 2026-12-23 (t289, VM 108 stock 3365, first boot after a power cut; KDL with lock owners): the consumer 153
  HOLDS the device interface receive lock and the "net interfaces" lock while in ipv4_receive_data ->
  AddressForDestination, waiting for the virtio Interface lock held by SLAAC 157, which waits for the receive lock.
  That is exactly the #1529 deadlock. Stock 3365's network stack add-on is from 2026-12-19 04:35 and has no
  run_device_handler (added by #1529, merged 13:20 UTC that day), and test packages replace only kernel/bfs/fat, so
  every test machine still runs the pre-#1529 stack (t285's r3 run too: same device_consumer_thread+0x154). Main is
  fixed. No new bug. It stays until the test machines move to a base with #1529 (test-machine update at a quiet
  point). Dump: nvmm-audit/boot-stall/2026-12-23-t289-vm108-stock-kdl-owners.txt. The hda line where serial logs
  stop is only the last boot message; the system comes up without network.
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

## virtio-scsi disks at LUN 1+ (user request, 2026-12-14)
#1613 MERGED 2026-12-22 (hf merged/scsi-lun-nonzero). Left, promised on #1613: an autosense LUN follow-up PR, and one boot on a real SATA machine (needs the user). Hot-add rescan on a virtio-scsi event is still not done. alan-be has the virtio_scsi hang fix (one request at a time) as its own PR.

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
2026-12-23: DruSatori split the declarations and the two stub return values out of #1352 into #1912 ("broadcom43xxn: declare what the glue calls instead of relaxing errors", head 749c9b5787). Reviewed: Not ready (build-only testing); brcms_c_stf_phytxchain_sel() turned out to have no caller (brcms_c_beacon_phytxctl_txant_upd() is never called), so the only runtime change is brcms_b_txstatus() returning false. #1352 still carries the clang -Wno-error Jamfile lines. Recheck the gcc 15 native build and drop the VirtualBox UserBuildConfig when #1912 merges.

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

## pwrite() returns a short count when the file is cut by open(O_TRUNC) during the write: SUBMITTED as #1788 (#1658 merged 2026-12-22)
ftruncate() case: #1658. open(O_TRUNC): #1788 (hf submitted/bfs-open-trunc-gaplock), 32-bit, x86_64 and laptop 0 short writes. Nothing left but the merge.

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

## 32-bit disk I/O panics under write+truncate load (nvmm-audit, 2026-12-20): both submitted (#1758, #1768), waits for merge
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
of a short write; bfs_write_stat returns a failed fill (abort restores the size). Needs #1495 (allocator restore on
abort; panics without it) and #1772. A/B clean on both archs on the full stack; soaks queued; laptop, PR.md to do.
DUPLICATE 2026-12-22 (PR watcher): alan-be (nvmm-audit) is fixing the same bug from a private report on #1658 (user: public PR crediting Akakor), local branch bfs-short-growing-write 8eb2fb19bd, in testing. perf-scaling and alan-be to agree on one fix before any PR.
RESOLVED 2026-12-22 (perf-scaling with alan-be): one fix, alan-be's 8eb2fb19bd (Reported-by Akakor) goes up; perf-scaling opens no PR. Compared: same zero-fill change, same cut-back idea; theirs also cuts back on the error path under fGapLock (better); mine also returned a part-written-then-failed write as a partial count (offered to them, their call). My tests and evidence (hf bfs-short-write/) offered for reuse.
SUBMITTED 2026-12-22 as RenkuOS/Source#1852 (nvmm-audit, Coldfirex:bfs-short-growing-write, stacked on #1495): x86_64,
32-bit and laptop A/B clean (hf submitted/bfs-short-growing-write). Waits for review and #1495.
Sibling for later: ext2 Inode::WriteAt has the same pattern (grow, ignored fill error, no cut back after a short write).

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

<!-- moved from TODO.md 2026-12-21 (second pass): items already looked at -->

## App audits: leftovers (app-audits/README.md)
- Minor code-reading findings listed in app-audits/README.md (StyledEdit, Expander, CodyCam). Not started.

## NVMM: follow-ups (nvmm-audit/README.md, performance.md; #1234 nvmm-user-copy-order merged 2026-12-17)
Not for submission alone: nvmm-ept-flush-reset (correct, no measurable effect).
Submitted: #1261 nvmm-nested-protect (move to merged/ when merged).
#1234 review (12akakor, 2026-12-12): nvmm_control_hook() passes the caller's data pointer to user_memcpy() without
IS_USER_ADDRESS() too (pre-existing). Separate PR, now possible: #1234 merged (it adds the check to os_copy_from/to_user).
Unexplained: 4-vCPU Alpine fork 1.3 s on the Dec 8 nightly kernel (2027-18) vs 0.45 s on the LAB kernel. That
"2027-18 + U" run almost surely used the stock packaged driver (U panics on that kernel; README "driver
overrides"), so compare stock driver vs U on matching kernels before hunting a kernel change.
Later (performance.md): x86_cstates latency-aware state choice (core; 56 us -> 5.5 us wakeups when blocked);
runtime_loader __tls_get_addr fast path (8.6 ns extra per access); nvmm_vcpu_stop() (NetBSD libnvmm v2; QEMU still signals,
but a kick can no longer be lost: s3 fix, IPI latency); 2 MB EPT pages; BFS small-append
cost (2.7 us). Robustness PR from the code-read list in README (unchecked allocations, new/free mismatch, etc.).
From kvm-unit-tests (README "Second round"): libnvmm emulator has no ADD (a guest ADD on device memory aborts
QEMU); unknown MSRs read 0 instead of #GP; s3 test fails because libnvmm is v1 (no nvmm_vcpu_stop): QEMU re-enters
the guest after a stop request (README).
Tools kept: nvmm-audit/test/dfly-port (calc-vm, toyvirt, smallkern), cpuidmask.c, kut.sh (kvm-unit-tests runner).
Laptop: qemu 8.2.2 left installed; ~/nvmm workspace kept (kvm-unit-tests in ~/nvmm/kut, demo port in ~/nvmm/dfly).
VM 108 also has the ~/nvmm test kit.

## libnetapi audit: leftovers (libnetapi-audit/README.md)
- Audit items 8 and 10: on hold (user's choice, 2026-12-11).
- About 15 code-read findings in the README, not started.

## BUrl and Services Kit audit (services-kit-audit/README.md, started 2026-12-12)

- Optional, only if the user or a reviewer asks: follow-up PR so BUrl(const BPath&) encodes its
  path (only that constructor, not the general encode flag; B3 stays closed). Offered in the
  #1372 reply. Callers: WebPositive BrowserApp.cpp:512, BrowserWindow.cpp:1009.

## Media Kit (ffmpeg add-on): encoder leftovers
Background: mediaconverter-audit/results/aenc-matrix.txt, mediaconverter-audit/trac-checks.md.
- One avcodec_receive_packet() per sent frame: no encoder offered returns more than one packet per frame, so
  harmless today.
- The writer offers FLAC for dv/mpg muxers that reject it; avformat_query_codec() returns "unknown" for
  dv/mpeg/ogg, so filtering needs a per-muxer table or a writer query in the plugin API. The error shows at the
  first write.
- Opus (needs resampling to 48 kHz) and MP3 in AVI are not offered (Trac #9616 leftovers).
- Trac #14330 (two tracks after changing the output format): not reproduced; ask the reporter for a sample.
- Trac #11657 (b): MediaConverter converts one file at a time; parallel files (4 parallel encodes gave ~3.4x
  throughput on the laptop); also possible: threaded color conversion (sws).

## MediaPlayer: a second video stream is selected but not shown

Seen 2026-12-09 on the laptop, RenkuOS main 4fc9da25f (stock MediaPlayer and with the
mediaplayer-video-track-size fix). green2.mkv: stream 0 320x240 testsrc, stream 1 640x480 green
(made with ffmpeg on VM 101, recipe in mediaplayer-audit/STATUS). Video > Track 2 (mpsend 10001):
the log shows a new MediaTrackVideoSupplier (_SwitchFormat), but the picture keeps showing stream 0.
Not investigated: BMediaTrack index vs. stream mapping in the ffmpeg reader, or the producer/proxy
keeping the old supplier's frames. Needed to runtime-test the decoded path of the track-size fix.

## net_server: no address at boot, one CPU at 100%

Seen once on 2026-11-30 on the VM with the udp-unicast-enqueue overlay.
DHCP_OFFER and DHCP_ACK were received, then "DHCP status = Bad port ID",
a retry, and net_server spun. Restarting net_server 10 times did not
reproduce it. Probably not the DHCP deadlock (#1130): that one leaves the
threads waiting, not spinning. Not investigated (on request).

## WebPositive: saved logins wiped by a second launch or any quit

CredentialsStorage.cpp: both static instances save in their destructor
without checking fPersistent or fSettingsLoaded. A process that never
needed a login (normal quit with no auth prompt, or a second launch that
only forwards its arguments) writes an empty CredentialsStorage; the
session-only instance also writes "don't remember" logins to the same
file first. Seen 2026-12-01: the file was rewritten as an empty BMessage
by a forwarding second launch. Fix: save only from the persistent
instance, only if loaded and changed (same as webpositive-history-save).

## WebPositive: history order is undefined

BrowsingHistoryItem::operator< is `date < || url <` (not a strict weak
ordering) and _AddItem inserts at the last index where item < existing,
so the list order is arbitrary. Anything that assumes it is sorted (the
old autocomplete grouping) is unreliable. Left alone in
webpositive-history-save.

## IPv6 multicast (found 2026-12-08 during PR 802 v2 review; re-scoped 2026-12-12)
Already done by others: janos-szenfner on main (dce7d495f0 ref leak, baa5890da2 template sync incl. ClearStates in
the destructor, b46e1f100c) and open PR #1183 (deliver_multicast socket refs, IPv4+IPv6 = the close-while-joined
use-after-free). Open janos PRs in the same file: #1194 (RFC 3678 joins), #1129 (MCAST_* option size).
- NEW (2026-12-12): virtio_net reopen hang: after ifconfig --delete freed the interface, the re-add hung in the
  virtio device reopen (no MSI-X line, syslog stops, no panic), 1 of ~22 reopens on VM 108 under an IPv6 flood.
  ipv6-leave-busy-interface/results-vm108.txt (4-L). Not started; needs a KDL look (bt of ifconfig) next time.
  2026-12-15, VM 109 (32-bit), stock and with net-receive-lock-order: after `ifconfig --delete /dev/net/virtio/0`
  the re-add fails every time ("Could not add interface: General system error", 15 tries in 15 s), with and
  without traffic: 9 of 9 runs with that fix, 8 of 8 readable runs without. Needs a reboot. Not a hang, no lock
  waiters in KDL. submitted/net-interface-lock-deadlock/readd.sh. Cause not looked for.
- IP_MULTICAST_IF / IPV6_MULTICAST_IF (2026-12-12): IPv4 getsockopt = PR #1290 (submitted/ipv4-multicast-if-getsockopt/);
  IPv4 send = #1112 (idumych), IPv6 = issue #1142 (wait for #1112). Original note: setsockopt deletes protocol->multicast_address while
  the send path (ipv4_send_routed_data / ipv6 send) reads it without any lock -> use-after-free if a send races
  the option change on the same socket. IPv4 takes sMulticastGroupsLock in setsockopt only, which protects
  nothing. Both stacks; not started. Check first whether the socket layer serializes send vs setsockopt.

## Interface not freed under a multicast flood (no multicast sockets)
- 1 of 4 flood-only runs on main (VM 108, 2026-12-08): removed virtio interface never torn down, re-add fails
  "General system error", network lost. Not group references. Investigate later (buffers holding
  interface_address refs?).
- Clue (C5/F2/B6 syslogs): failing runs log exactly one 'virtio_net: acquire_sem(rxDone) failed (Bad semaphore ID)'
  (device closed) and then no teardown; later deletes have no effect, joins keep working. Removal gets stuck after
  the device close. Next: Alt+SysRq+D via Proxmox sendkey + vga=std screenshot (snap108.sh) for thread backtraces.

## ShowImage: possible speed-ups (measured 2026-12-09, laptop i7-7700HQ, libjpeg-turbo 3.1.4.1, files in cache)
- Cold open: 2 MP 0.1 s, 12 MP 0.27 s, 48 MP 0.8 s. App start ~50 ms; JPEG decode is most of it (~100 Mpx/s,
  single thread, SIMD active); ShowImage's own window work ~4 ms; first draw 15/38/78 ms (2/12/48 MP).
- Next image: <= 50 ms when preloaded; stepping faster than one decode per picture waits for the decode (by design).
- Possible improvements, none done:
  - JPEGTranslator: ask libjpeg-turbo for BGRX directly instead of RGB + own conversion (translate is 10-13% slower
    than raw libjpeg; raw BGRA output costs ~3%).
  - First draw of a new big bitmap: app_server's first touch of the memory (2nd draw ~4 ms). Kernel soft-fault cost
    per page; a fault-around (map neighbouring resident pages) would help every app. Needs its own investigation.
  - Decode at screen size first (bitmap:maxPixels from the large-images PR): only ~25-35% faster, entropy decoding
    dominates. EXIF thumbnail as instant preview would be the bigger win for huge photos.
  - Unexplained: ~1 in 10 48 MP decodes inside ShowImage take 2x (1.3 s); not seen in a standalone decode loop.
- Not measured: cold disk cache, other formats (PNG/WebP/...), slower machines. Tickets #12205/#11968 not read
  (dev.haiku-os.org blocks automated fetches).

## Post-quantum cryptography support (user request, 2026-12-12)
First-pass review done: pqc-review/STATUS (TLS already hybrid X25519MLKEM768 on x86_64/x86_gcc2/arm64; SSH PQ
on x86_64). Open work, in order:
- riscv64: openssl3 3.0.14 -> >= 3.5.
- Package/repo signing: Haiku repos are minisign-signed (Ed25519) but pkgman never verifies; RenkuOS repos unsigned.
  Step 1 verify repo.minisig in the package kit (OpenSSL can do it, see pqc-review), step 2 add a hybrid
  ML-DSA signature. SAVED FOR LATER (user 2026-12-12: "no, save for later"); plan in pqc-review/STATUS.

## Performance and scaling audit: open items (perf-audit/README.md)
- F19 page allocator: thread page faults collapse (VM 109 pagechurn threads 479k -> 35k pages/s); measure on the 8-core laptop (bench/pagechurn.c), then decide on a per-CPU free-page cache.
- F24 follow-up: registrar timer_thread cost per message (BList::IndexOf over all runners, EventQueue memmove per firing); limits 1000 runners x 10 ms even with #1370.
- F25 (nice-19 hogs slow program start 15x): decided 2026-12-13 to record only (floor fix starves niced threads; #1274 does not cover it). When #978 or #1105 merges, rerun the shell-loop + forklat test with two nice-19 cspin (results/vm108-f25-sched-kernels.txt).

## MediaPlayer: feature gaps vs VLC / mpv (saved 2026-12-14, user request)

List in mediaplayer-audit/feature-gaps.md. Next step: check each against RenkuOS PRs and upstream Haiku,
then rank (speed control in the UI looks easiest; hardware decoding the biggest).

## t15585 lead: stress-ng filerace/revio stall stock BFS (from nvmm-audit)
2026-12-14, reported by nvmm-audit (alan-be): on stock bfs, stress-ng
--filerace 2 / --revio 2 (30 s, on /boot/home) stall VM 108 and VM 109:
no KDL, ssh and I/O gone for minutes, checkfs afterwards not done in
15 min. Logs: alan-be's session scratchpad bfsk/soak-108-stock and
soak-109-stock. Next: reproduce on VM 108 under a snapshot, take
thread stacks (bt of the blocked threads, journal and block cache
state) during the stall; check whether it is the journal-full wait.

## HaikuBench: changes to make it work better on RenkuOS (saved 2026-12-14, user: revisit later)
https://github.com/atomozero/HaikuBench (main, last push 2026-08-04; author atomozero, who also wrote RenkuOS's
intel_cpu_thermal). Runs on RenkuOS as is; read only, not built or run. Nothing posted upstream yet: an issue or PR
there is public under the user's account, so ask first.
 1. OS shown as Haiku: GetHaikuVersion() uses uname(), whose sysname RenkuOS libroot hard-codes to "Haiku", so
    exports say "Haiku hrev60072+2732 ..." and mix with Haiku on leaderboards. Read /boot/system/data/renkuos/build
    (build/jam/RenkuOSRules; AboutSystem reads it) and report "RenkuOS build N (hrev...)" + a distro JSON field.
 2. Temperature only from /dev/power/acpi_thermal/0..7 (MainWindow, TempOverlay, StatsCollector, Bench2DWindow),
    zone 0 labelled CPU and 1 GPU. Also read power/intel_cpu_thermal (RenkuOS only), pch_thermal, amd_thermal (same
    "Current Temperature:" text) and label by driver.
 3. "Syscall overhead" times system_time(), which on x86 does not enter the kernel: use a real syscall.
 4. No pthread_mutex/rwlock contention test, so RenkuOS's #1464/#1465 lock work cannot show; add one.
 OK as is: accelerant list matches RenkuOS (virtio_gpu.accelerant etc.); recipe builds x86 secondary on gcc2.
 Minor: Machine ID (CPU|cores|RAM) collides for identical machines.

## Network compliance tests with packetdrill (started 2026-12-21, bfs-reset; record: packetdrill/STATUS)
packetdrill checks TCP/UDP behaviour packet by packet against scripted expectations (RFC 9293 TCP, RFC 768
UDP, congestion control, options, timers). Remote mode: the packetdrill server runs on VM 101 (Ubuntu
26.04.1) and injects and checks packets on the wire; the client half has to be ported to RenkuOS (size of
that work unknown). Then run the upstream test scripts against RenkuOS and compare with Linux running the
same scripts. Each failure gets the RFC section and the Linux/BSD behaviour in its write-up.
Planned to start after the stress-ng batch; all 15 batch fixes are merged. VM 101 stays shut down except
while it is used (setup script vm101.sh).


## Media checker panic on diskimage unregister of a mounted image (bfs-reset, 2026-12-22)
- VM 110 x86_64, main kernel 4e920a21cf (+ #1656 test bfs): `diskimage unregister` and `rm` of an image whose BFS volume was still mounted (unmount had failed "busy") -> KDL in thread "media checker": NULL deref at `KPartition::UninitializeContents+0xc3` <- `KDiskDevice::UninitializeMedia` <- `KDiskDeviceManager::_CheckMediaStatus`.
- Not checked on stock yet; needs a crash-capable VM (not VBox). Check RenkuOS/Haiku PRs and tickets first.

## BFS InodeAllocator::Keep(): publish_vnode() failure leaks the Inode (bfs-reset, 2026-12-22)
- Found by alan-be in review of the mkfs fail_io sweep (t248). In `Keep()`, after `publish_vnode()` fails, `fTransaction` and `fInode` are still set to NULL, so `~InodeAllocator()` neither frees the inode's block in the transaction nor deletes the `Inode`; the VFS frees only its own vnode. Possible fix: return before clearing the members when `publish_vnode()` fails, so the destructor cleans up (check that `remove_vnode()` on an unpublished ID is harmless, and the listener removal).
- When it happens: `publish_vnode()` fails on low memory or "vnode already exists" (a leaked removed vnode, the case #1656 fixes). Separate PR after #1656 and #1767 (alan-be's 0578470d77 makes `Inode::Create()` check `Keep()`'s result); the change sits next to #1656's `fCreatedInTransaction` hunk, so stack it on #1656 or wait for its merge.
- Haiku has the same code. Needs a fault injection (publish_vnode forced to fail) for the A/B.

## BFS: I/O completion thread deletes a file and waits on the journal (found 2026-12-22, bfs-reset)
A BFS image file on /boot under stress-ng, with rm of files on /boot alongside, hangs /boot writes
(stock 3365: 5 of 5 runs, VM 110). KDL: the disk's I/O scheduler notifier thread runs
bfs iterative_io_finished_hook -> put_vnode; when that is the last reference to an unlinked file,
bfs_remove_vnode starts a transaction there and blocks on the journal lock, while the lock holder waits
for I/O that only this thread completes. Details in submitted/bfs-no-early-block-reuse/STATUS. Not
fixed; check RenkuOS/Haiku/forks first. Likely direction: defer the final put_vnode out of the hook.

## perf-scaling (4b00da) active items, claimed 2026-12-22 (CLAIM BEFORE CODING rule)
- vfs-notifier-vnode-free (#1875 open, hf submitted/vfs-notifier-vnode-free/, 1081d933c2): scsi notifier frees
  a vnode and waits for the BFS journal; fix = put_vnode_async in the iterative I/O finished hook. Laptop fix run clean;
  VM 110 A/B running; then 32-bit, PR.
- bfs-index-walk-error (#1819 open, hf submitted/bfs-index-walk-error/, 736e5696ff): #1614
  review follow-up (a failed index walk must not fail the update). Soak open, then PR.
- block cache v3 (block_cache: do not drop the lock to reuse or free an unused block, 49f1d4bbb8; hf
  block-cache-unused-write-assert/): PR not opened yet.
- fat-cluster-double-free (66a8e8173c), fat-fsync-nested-read-deadlock, fat-hdd-write-eio (hf folders of those names):
  parked behind the items above; owner perf-scaling.
- bfs-short-write: SUPERSEDED by alan-be's bfs-short-growing-write (see the BFS short write entry above); no work here.

## nvmm-audit (alan-be): open work not listed elsewhere (added 2026-12-22 under the claim rule)
- #1680 bfs-append-atomic (O_APPEND writes overwrite each other): rebased on main df33b144cd as b567288fb4 (local
  bfs-append-atomic-v2), not pushed; x86_64 t269 clean; 32-bit t270 queued on VM 109; then push + ask Kevin again.
- #1732 bfs-index-key-length: rebased on 41e3a916cf (conflict with #1614), pushed 3d1fbe2236; retest t272 (VM 108).
- #1757 page-writer-truncated-transfer: rebased on 41e3a916cf after #1774 merged (virtual_end + B_PARTIAL_WRITE),
  local 173bde7517, not pushed; retest t272 (VM 108), then push and ping 12akakor.
- AHCI: report failed reads and writes (branch ahci-report-rw-errors 84952359b5, hf ahci-report-failed-io/): not
  submitted; 32-bit healthy-disk run, REVIEW.md, then PR.
- virtio_scsi: one request at a time with 2 LUNs: submitted 2026-12-22 as #1817 (hf submitted/virtio-scsi-one-request/).
- bfs-short-growing-write: submitted as #1852 (see the "short or failed write past the end" entry above).
- #1558 vfs-disconnected-fd-close (put_fd race; head 9670f75f3e, approved 1/2 by DruSatori): owner nvmm-audit, no change
  planned. bfs-reset stacks the #1801 rework on it (the select_fd() recheck goes in #1801); tell them before any #1558 push.

## stress-ng runs sometimes end after 1 s instead of -t 60 right after boot (found 2026-12-22, bfs-reset)
Seen on stock 3365 on the laptop (1 of 10 boots) and with the #1809 kernel (laptop 2 of 12, VM 108 once): `stress-ng --fifo 2 --pipe 2 -t 60` as the first run after boot; every instance exits after 1 bogo op and reports success, wall clock confirms ~1 s. Logs in submitted/fifo-time-usecs/STATUS (2026-12-22 15:36). Not looked at yet (clock step after boot vs. stress-ng's time check). Not claimed.

## BFS: power cut under an append + truncate load leaves a corrupt volume, Volume::Panic on read (nvmm-audit, 2026-12-22)
CLAIMED by nvmm-audit (alan-be), no branch yet. Found in t273b (VM 108 x86_64, 4 GiB SATA scratch disk; stack main
41e3a916cf + #1495 + #1657 + #1772, bfs 558539d9 = no short-write fix): 4 writers append 64 KiB-1 MiB chunks, cut a
third off at random, sync now and then; qm stop after 20 s.
- Cut 1: mount warns "Could not find value in index size/last_modified" for inodes 524291 and 524293 (stale entries
  removed); then 10 x "ahci: ATA command 0x25 failed: status 0x41, error 0x04" on the scratch disk (READ DMA EXT
  aborted: QEMU does that past the end of the disk) -> a block run likely points outside the volume.
- Cuts 2-4: reading the files back (tr) -> "Disk corrupted... switch to read-only mode!" + "BFS panics!" (KDL).
- Not yet known: whether plain main does it, whether the fix changes it, which check fired (no bt: nobody at KDL).
Next: t275 = main / base / fix, power cuts, bt via qm sendkey at KDL, checkfs before reading; serial in nvmm-audit/.
- t275 (2026-12-22, same VM and load; md5 loaded): base, main (kernel 7f3c3d80, bfs 99c19667), base + #1718's 3 commits
  (bfs f91bd2eb), base + short-write fix: 4 cuts each, 16 in all: NOT reproduced. 0 KDL, checkfs -c 0 every cut, no old
  disk data in any file (0x02 fill never seen). Sub-page zero runs at the end of the written range in all variants (base 1,
  main 1, b1718 5, fix 1 of 16 files). The AHCI 0x25 aborts (360) and index warnings (28) also appear in t275, so they
  are routine after a cut, not a sign. Next: t276, 15 cuts each on base and main (3 fresh volumes x 5).
- t276 (2026-12-22): base 15 cuts (3 fresh volumes x 5), main 3 cuts: NOT reproduced (0 KDL, checkfs 0 every cut). So far 1
  corrupt series in 9 (about 1 in 40 cuts). Base vol 2 cut 4: two 8 KiB zero runs in the MIDDLE of a 3.4 MB file (zeros, not
  the 0x02 fill: data lost, not leaked; the parked ordered-data topic, not reopened). Main cut 4: the boot stall (see that
  entry). Next: t278, 40 cuts on base, KDL thread dump (Alt+SysRq+D) if a boot stalls.
- t278 (2026-12-22, base, 8 fresh volumes x 5 cuts; died with the PC reboot after 39 cuts): NOT reproduced (0 KDL,
  checkfs 0 every cut, no boot stall). Two cuts left OLD DISK DATA (the 0x02 fill) in a file: 64676 and 392917 bytes =
  the parked stale-data bug, recorded only. Tally: 1 corrupt series in 17 (t273b), about 1 in 80 cuts.
  Note: the scripts' ssh banner check (bash /dev/tcp) can come back empty while sshd answers; ping is the reliable part.
- t281 (2026-12-22 22:58-23:58, VM 108, base, 8 fresh volumes x 5 cuts = 40): NOT reproduced (0 KDL, 0 serial
  PANIC/ASSERT, 0 boot stalls, checkfs exit 0 40 of 40). Tally: 1 corrupt series in 25, about 1 in 120 cuts. VBox
  hunt (t279) did not run: the guest started headless is unreachable through the host firewall (needs the user).
- t283 (2026-12-23 00:47-02:07, VM 108, base, same load): REPRODUCED after 28 cuts (series 6, cut 3; tally 2 corrupt
  series in 31, about 1 in 130 cuts). Mount after the cut replayed nothing (log start = end), then the first read of
  w1 (tr) -> "invalid run(1515870810,23130,23130)" = 0x5A5A5A5A/0x5A5A = the test's own "Z" data, "BFS panics!", bt:
  Volume::ValidateBlockRun <- Inode::FindBlockRun <- bfs_get_file_map <- FileMap::_Cache <- vfs_read_pages <-
  Inode::ReadFileAt. Scratch image saved (Proxmox host, not in hf). Offline look at it: w1's indirect array run
  (9,18525,4) holds 4 blocks of "Z" file data; its last direct run is (9,18301,224), which ends exactly at 18525.
  Only w1 owns those blocks, and the bitmap marks 18525-18528 used and 18529+ free, so this is not a double
  allocation. Because the log was empty, the indirect block had already been written home. So file data was written
  over it AFTER that write (or the home write never happened). Likely: w1's direct run 11 was longer before a
  truncate, and the freed tail was reused as the indirect array; then a late data write went through a stale
  mapping, or a dirty page of the old tail was written back. Code read so far: bfs_get_file_map clips extents to
  round_up(size) (preallocation never mapped); FileMap::SetSize/_InvalidateAfter cut at the new size;
  block_cache_discard is cleared by get_writable_cached_block. No culprit found yet.
  Next: t284 (stock 3365, no install): the same load with unmount/mount instead of power cuts, 100 rounds, to see
  whether a cut is needed at all and whether stock has it.
  Mechanism (code, main 1de195b389): Inode::SetFileSize runs _ShrinkStream (frees the tail blocks) BEFORE
  file_cache_set_size/file_map_set_size, and VMCache::_FreePageRange does not wait for a page under writeback (it
  clears busy_io and lets the write finish to the old disk spot). Without #1718 ("no early block reuse",
  bfs-reset) the allocator hands the freed tail straight back (here as w1's indirect array), so a queued write of
  the old tail can land on it. bfs-reset: #1718 closes the reuse window until the freeing transaction's log write,
  but not a write that comes later still. Next: t285 = t283 load on #1718 r3 (kernel a0f9e269, bfs 1c46bc7d), 80
  cuts. Clean -> evidence for #1718 (window smaller, not proven gone). Corrupt -> separate late-write bug (mine).
- t284 (2026-12-23, VM 108, STOCK 3365, kernel ea0c935c bfs 8d4446d7, nothing installed): the same writers, with
  unmount/mount instead of power cuts, 20 fresh volumes x 5 rounds = 100: 0 KDL, checkfs exit 0 100/100, 0 bad bytes.
  Not conclusive at about 1 in 130, but no sign the corruption shows without a cut.
- Running: t285 (VM 108, #1718 r3, 80 cuts) and t286 (VBox, #1718 r3, 40 cuts, second hypervisor). t279's script
  never worked: its power-cut function was called cut(), which shadowed cut(1), so every "md5sum | cut" check
  power-cycled the VM (fixed as pcut in t286).
- t287 (2026-12-23, laptop XPS 15 9560 NVMe, stock 3365, 4 GiB image file on /boot, nothing installed): t284's
  unmount/mount load, 10 volumes x 5 = 50 rounds: 0 checkfs errors, 0 bad bytes, 0 hangs.
- t286 (2026-12-23 03:41-04:35, VBox RenkuOS-64, #1718 r3: kernel a0f9e269, bfs 1c46bc7d, md5 loaded; 8 fresh volumes
  x 5 = 40 VBox poweroffs): NOT reproduced: 0 KDL, checkfs exit 0 40/40, no "Disk corrupted", 0 boot stalls. Parked
  data-only effects still there (recorded only): sub-page zero runs in 17 file checks, and one cut (series 6, cut 1)
  left 350946 bytes of OLD DISK DATA (0x02 fill) in w1 = the parked stale-data bug, which #1718 does not address.
- t285 (2026-12-23 03:33-06:06, VM 108, #1718 r3, md5 loaded; 16 fresh volumes x 5 = 80 qm stop cuts): NOT
  reproduced: 0 KDL from BFS, checkfs exit 0 80/80, 0 serial PANIC/ASSERT. Data-only (parked): 25 file checks with
  sub-page zero runs, two cuts left old disk data (392929 and 1048289 bytes of the 0x02 fill). With t286: 120 r3
  cuts, 0 metadata corruption (base: 2 corrupt series in 31). One boot "stall" (series 4, cut 3): see the boot-stall entry.


## intel_extreme: security and correctness audit (pr-watch, claimed 2026-12-23, user request)
Owner: pr-watch (peers told 2026-12-23; nothing open from them in intel_extreme). Scope as queued: kernel driver
src/add-ons/kernel/drivers/graphics/intel_extreme/ and accelerant src/add-ons/accelerants/intel_extreme/, with the
security-reviewer skill and the #1897 reference: ioctl input from userland (lengths, indices, user_memcpy), the shared
info area cloned to app_server, MMIO/GTT ranges, interrupts and hot-plug, teardown. Do not duplicate the open PRs
#1789 (Kaby Lake ULT GT3), #1752, #1456, #1453, #1460, #1438, #1746, #1745, #98. Also look at the internal-panel check of
45dc2bd183 ("offer intermediate modes on high-DPI panels", tested on an XPS 15 9560 before that check was added; alan-be).
Test machine: the user's laptop (Dell XPS 15 9560, i7-7700HQ, HD Graphics 630 8086:591b, plus GTX 1050 Mobile which
RenkuOS leaves alone), stock 3365. First data 2026-12-23 (read-only): intel_extreme drives the eDP panel on DDI A; the
mode list goes up to the panel's 3840x2160, the desktop runs at 2560x1600 75 Hz (an intermediate mode from 45dc2bd183 via
the panel fitter); every boot spends dozens of DP AUX transfers with "aux reply defer" and "IO Error. 7 attempts" on DDI B
and C (no display attached); "Power: DDI A enabled: false" logged when the screen blanks.
Next: code read (ioctls, shared info, GTT/MMIO bounds, interrupt handler, uninit), then userland tests on the laptop
(mode list, mode set to panel modes, DPMS) with the syslog kept.
## DriveSetup and BFS: say RenkuOS, not Haiku (pr-watch, branch drivesetup-renkuos-text, claimed 2026-12-22)
User request 2026-12-22; the user picks which strings change. Installer already says RenkuOS (HAIKU_DISTRO_COMPATIBILITY_OFFICIAL).
Candidates on main b2f4bd0324: drivesetup MainWindow.cpp 1694 "Set the disk up for booting Haiku instead?", 1862 "Set this disk up
for booting Haiku?", 2102 "Could not create the Haiku partition.", 2175 EFI note "installing onto the Haiku partition"; bfs
InitializeParameterEditor.cpp 157 "booting Haiku must have query"; FATAddOn.rdef and IntelDiskAddOn.rdef long_info "Haiku ...
disk add-on.". App signatures (application/x-vnd.Haiku-*) stay: changing them breaks settings, catalogs and launches.
USER 2026-12-22: change all of them (DriveSetup alerts x4, BFS format note, FAT/Intel long_info), and write "RenkuOS" outright
(not the HAIKU_DISTRO_COMPATIBILITY_OFFICIAL switch: RenkuOS nightlies and CI build with --distro-compatibility default, so
that switch shows the neutral text). Update the catkeys in the same commit, as c9244e4830 did. Side note: Installer's
"no BFS partition" text has RenkuOS only in the OFFICIAL branch, so RenkuOS builds show "This operating system". USER 2026-12-22: yes, fix it in the same PR (say RenkuOS outright).
Status 2026-12-23: rebased onto main e10607964c as 302bef3aa2 (fork branch drivesetup-renkuos-text, no PR yet), 36 files +75/-83. Fix found before the PR: the 31 BFS catalogs kept the old header fingerprint after the key change; recomputed (a checker matching all 32 catalogs on main agrees; the runtime plain-text loader enforces it, the linkcatkeys build check is #if 0). Built x86_64 on VBox (DriveSetup, Installer, bfs, fat, intel: all OK) and the changed objects with x86_gcc2 on VM 109 (OK). Next: look at the texts, reviews, then the PR.

## Servers: HP ProLiant DL380 G6 and Dell PowerEdge R210 II, boot and run RenkuOS (pr-watch, claimed 2026-12-22)
User request 2026-12-22: the machines arrive soon. Will they boot and run RenkuOS? If not, port or write the drivers needed to boot
and for basic use. Desk check on main b2f4bd0324 (hardware from the usual specs; confirm with listdev once the machines are here):
- CPU/chipset: Xeon 5500/5600 on Intel 5520 (DL380 G6); Xeon E3-1200 on Intel C202/C204 (R210 II). Both are plain x86_64, no blocker.
- Boot firmware: legacy BIOS (DL380 G6 has no UEFI; R210 II: check). The RenkuOS BIOS loader is still in the tree.
- Storage, DL380 G6: Smart Array P410i (PCI 103c:323a) has NO driver (no ciss/hpsa in RenkuOS, Haiku, R5OS; AirOS not checked
  yet). It has no HBA mode, so the internal disks can't be used. Boot from USB (EHCI/UHCI are there) until ciss is ported
  (FreeBSD sys/dev/ciss, BSD licence).
- Storage, R210 II: onboard C200 SATA works with our ahci if the BIOS is set to AHCI (not ATA/RAID). A PERC H200 (LSI SAS2008,
  1000:0072) would need FreeBSD's mps (none in the tree); a PERC S100/S300 is software RAID, so use AHCI mode instead.
- Network: both onboard NICs need FreeBSD bce: BCM5709 (14e4:1639, NC382i) in the DL380 G6, BCM5716 (14e4:163b) in the R210 II.
  broadcom570x ships only if_bcereg.h (for brgphy); if_bce.c isn't ported. Port bce into broadcom570x (or its own add-on) via
  the freebsd_network compat layer. Until then: a supported PCIe NIC (Intel ipro1000) or a USB NIC.
- Video: DL380 G6 ATI ES1000 (RN50), R210 II Matrox G200eW: VESA framebuffer should work on both (no acceleration needed).
- Nice to have: iLO 2 / iDRAC6 virtual serial port for KDL, IPMI (no driver; not needed to boot).
Plan: (1) bce port first (both machines, and FreeBSD 14.1 sources match our compat sync), tested first on any BCM5709/5716 card,
or in VM 110 by passthrough if the host has one; (2) ciss port for the P410i; (3) on arrival, boot a nightly from USB on each,
listdev + syslog, confirm the list above, then decide on mps.
Searched 2026-12-22: RenkuOS PRs (bce, ciss, hpsa, SAS2008, mps, BCM5709/5716), haiku/haiku, R5OS (code and PRs): nothing; air/OS (airos-works/haiku): nothing. Ported code needs the Ported-from + Ported-from-license trailer pair (AGENTS.md).
USER 2026-12-22: port from FreeBSD 15.2, not 14.1, for bce, ciss and mps. Source: freebsd-src releng/15.2 @ 188a89823921121b43c933fdee8060a1775d8dab
(sys/dev/bce, ciss, mps + mps/mpi; all BSD-2/BSD-3, bce firmware BSD-2 QLogic). Note: our freebsd_network compat layer is synced to 14.1,
so the 15.2 drivers may need compat additions (if_t accessors, epoch, busdma); do those as their own commits.
Status 2026-12-23: bce ported (Coldfirex bce-port, 6c8907c087). Its audit of the Haiku side found two bugs, both fixed: bce_probe()
wrote through the NULL softc __haiku_probe_drivers() passes at load (a KDL on any machine; bge has the same guard), and
the glue INTx check read the status block, which detach frees before removing the handler. Load test on VBox running.
USER 2026-12-23: give ciss and mps the same audit when ported, before any hardware: glue (allocation, locking, error
paths, interrupt hooks), every compat call they make (probe without softc, bus_dma, MSI, taskqueues, sleeps, CAM),
comparison with the existing ported drivers (their __HAIKU__ changes), the checks of idumych's renku-driver-release
skill (references/compat-pitfalls.md: %D/%b printf, -errno, EWOULDBLOCK, sync attach; scripts/check_symbols.sh:
every undefined symbol exported by the kernel; implicit declarations as errors), and a no-hardware load test on a
snapshot VM (loading runs every probe).
Status 2026-12-23 (ciss): native SCSI SIM (no CAM in the tree) in busses/scsi/ciss, Coldfirex ciss-port 2d5cae2302 (WIP, 3 commits): verbatim cissreg.h + ciss_haiku.h + ciss.cpp from FreeBSD 15.2 ciss.c (board table, Simple and Performant transports, BMIC identify/status, logical drives as targets, polled internal commands). Builds -Werror clean on x86_64 and x86_gcc2; all 23 strong undefined symbols are exported by the stock 3365 kernel. FreeBSD issues not carried over: unchecked logical drive indexes, unclamped sense length and physical list, unchecked transport_offset. Not in v1: physical passthrough, notify thread, proxy buses, MSI-X, ioctl. Next: no-hardware load test on the 3596 base, review, then hardware.

## security-reviewer skill: CVE reference by severity and from several sources (user request, 2026-12-23)
Owner: pr-watch. Branch: agents-cve-sources (Coldfirex fork). Follows the user's comment on #1704 (2026-12-22): the reference in
Agents/skills/security-reviewer/references/linux-cve-patterns-for-renku.md counts the 1,000 highest-numbered Linux CVEs (about
two weeks of fixes, skewed by whatever is being fixed). Rework: weight by CVSS severity over a longer window, and add FreeBSD and
OpenBSD security advisories and the CISA Known Exploited Vulnerabilities catalog; a script to regenerate the counts.
Submitted 2026-12-23 as #1897 (submitted/agents-cve-sources). Waiting for review.

## Legacy nfs client: start RPC transaction IDs at a random value (found 2026-12-23, pr-watch)
Owner: pr-watch (not started, user asked to list it). src/add-ons/kernel/file_systems/nfs/nfs_add_on.c: each mount starts its
RPC xid at 0 and counts up, so replies are easy to match by guessing. Linux (sunrpc) and the BSDs seed the xid randomly.
Found while testing the #1897 reference on #1896; not caused by #1896. Before a fix: check upstream Haiku and the forks, and test
against an NFSv2 server.

## TCP: cap the duplicate-ACK counter arithmetic (found 2026-12-23, pr-watch)
Owner: pr-watch (not started, user asked to list it). TCPEndpoint::_DuplicateAcknowledge(): the uncapped uint32 counter times
the segment size wraps after about 2.9 million duplicate ACKs, and the congestion window then keeps growing. Low impact. Found
while reading #1877; not caused by it. Before a fix: check upstream Haiku and the forks, and write a packetdrill test (VM 101).
