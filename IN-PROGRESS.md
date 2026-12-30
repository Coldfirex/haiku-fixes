# Work in progress

Started and not finished: being investigated, fix written but not submitted, submitted and waiting, or parked.
Work nobody has started is in TODO.md. When an item here is finished, drop it (record it in its STATUS and in
merged/ or submitted/README.md).
CLAIM BEFORE CODING (user, 2026-12-22): before any fix or investigation, search this file and TODO.md, then add or update
the entry here with the owner session and branch, push, and SendMessage every session. A claimed item: message its owner.

## Fuzzing: BMessage, BArchivable, .hpkg/.hpkr readers and BFS images (started 2026-12-12)
Targets 1 to 3 of the fuzzing plan (plan and the targets not started: TODO.md). All BMessage, BArchivable and hpkg fixes
merged. BFS images #1495, #1496, #1504, #1512 and bad inode ids #1737 MERGED 2026-12-23 (merged/ folders).
Left unstarted: the infinite-timeout BMessage auto reply (fuzz/bmessage README "Noted"). Record: fuzz/bfs/REVIEW-STATUS.md.

## Audit the SMP and scheduler code (user request, 2026-12-12)
Fixes merged (#1263, #1274, #1275, #1281, #1296, #1297); record in smp-audit/README.md. Left, all minor, not started:
- KDL `cpu N` prints "PANIC: -1/8 CPUs are not trapped": after a hand-over the new CPU is still counted in sCPUsTrapped;
  the expected count should add 1 when sCPUTrapped[cpu] (debug.cpp:875). Cosmetic.
- invoke_smp_msg() gets haltCPU NULL in the multicast-self and !sICIEnabled broadcast paths (NULL deref if the message is
  SMP_MSG_CPU_HALT).
- low_latency.cpp rebalance_irqs(): uses other->CPUHeap()->PeekRoot() before ASSERT(other != NULL) and reads that core's
  CPU heap without its lock.
- arch_smp.cpp x2APIC ICR write after only sfence (multicast has sfence+lfence since 46b8479173; Linux mfence;lfence):
  candidate memory_read_barrier(), no reproduction, so not PR-ready.
- _user_estimate_max_scheduling_latency() priority formula always gives minimal_quantum below 120 (intent unclear).

## Stability with many disks attached (user request, 2026-12-15)
Owner nvmm-audit (alan-be). Plan and phase 1 (32-bit): many-disks-stability/STATUS.md. Fixes from it merged (#1511,
#1593, #1616, #1657). Left: phase 2 (x86_64) load still hangs because virtio_scsi loses the bus with 2 LUNs on one
controller; fix #1817 MERGED 2026-12-25. Phase 2 load on main + #1817 (t317, 2026-12-24): 3 of 3 runs clean, 0 panic; #1817 now merged. USB phase on main (t318, laptop) clean. Mount/unmount loop (t319, 3 x 40 cycles x 9 disks) clean; brief (< 50 ms) EBUSY on virtio-blk volumes from an extra root-vnode reference, holder not found, harmless, parked (t320). Mixed fs (t321): hang on the FAT volumes only, handed to perf-scaling (FAT owner). Slow disks (t322) clean. Low memory (t324, 1 GB) clean. All phases done; left: #1817 merge, then move to done.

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
Owner nvmm-audit (alan-be) since 2026-12-19. Full history: xhci-stall-hang/STATUS.md. Seen once (2026-12-01, laptop,
Seagate 0bc2:ab26, with an old fsync patch no tree has now). Three repros (12-04 12 h, 12-18 4 h, 12-21 4 h on 3365)
found nothing; the Stall / "TRB not found" lines come only at plug-in and recover. The 12-19 laptop freeze was not XHCI
(page tables, #1756; "Failed to write page" lines, #1757). No further repro planned unless the hang is seen again.

## #1448: USB unplug loops write-backs and loses boot-disk data (owner nvmm-audit since 2026-12-19)
Merged so far: #1563, #1592, #1593, #1657, #1717, #1774, #1875. Order of what is left:
1. #1718 MERGED 2026-12-26 03:00 UTC (f0ec26a8); #2049, #2073, #2090 and #1962 now conflict with main and need a rebase (owners told). #1779 file-cache-disable-endless-flush MERGED 2026-12-24 (656e11cb).
2. 2c dropped 2026-12-23 (user decision via bfs-reset): DruSatori's #1855 fixes the same journal panic; bfs-reset
   rebuilds its extras as a follow-up: #1962 (stacked on #1855 + #1718; hf submitted/bfs-journal-ioerror),
   commit 1 removes the "no space in log after sync" panic seen on USB pulls. Step 3 waits on #1855; test on
   #1855 + #1962 so the pull run is free of that panic (all 3 apply on #1962 head a67dfa09fe, checked 2026-12-23).
3. Then mine: io-scheduler-notifier-teardown, usb-disk-removed-request, vfs-unmount-root-ref (reviewed, PR.md drafted,
   x86_64/32-bit/laptop USB pulls done; all 3 apply on main f3caf70166 + #1855 d4fd6c1a37, checked 2026-12-23).
   When #1855 merges: rebase, one emulated-USB pull run (VM 110) + 32-bit on top of it, then submit, each PR naming
   the order, REVIEW.md refresh first.

## BFS: panic after a journal write error ("last transaction still open")

Owner bfs-reset. SUBMITTED 2026-12-23 as #1962 (follow-up to DruSatori's #1855, stacked on #1855 + #1718; record:
submitted/bfs-journal-ioerror/STATUS). Left: #1718 merged 2026-12-26; rebase + retest when #1855 merges too.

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

## BFS: allocation groups not rebuilt after checkfs writes its bitmap back

CLAIMED 2026-12-24 by nvmm-audit (alan-be), branch bfs-check-refresh-groups: DRAFT PR #2090, READY (2026-12-25), STACKED on #2049 (MERGED 2026-12-29, 48a0fe48; #2090 still merges cleanly and needs one more approval; rebased 2026-12-24: 82393ec42e on 82945d7802, main e2d39e62de; before: 155fe37300 on 899f07d69d; v1 on main kept as bfsgr-v1-main = a22e3d8cc0), testing.
CheckVisitor::WriteBackCheckBitmap() writes the check bitmap over the volume's ("TODO: update the
allocation groups used blocks info"), but the in-memory AllocationGroup info (fFirstFree, fFreeBits,
largest range) is not rebuilt; BlockAllocator::Reinitialize() is only used by resize. After a repair
that marks missing blocks in use, the next allocation can be given them: cross-linked files on release
builds, KDEBUG "PANIC: blocks already set!" in AllocationGroup::Allocate (VM 109 32-bit, 2026-12-24,
checkfs's own printf after the repair; serial log kept). Found by the #2049 review test (tt341 case R).
Pre-existing check in progress: t383 (VM 110, main + test-only injection). Checked: bfs-reset's #1718 r9,
#2010 r2, #2073 r2 don't touch it; no RenkuOS PR (open or merged) found. Same TODO, no rebuild, in Haiku master,
R5OS (haiku/ subdir) and AirOS. Meets #1718 (group rebuild after the last chunk, must not count pending frees as free).
Merge rule agreed with bfs-reset 2026-12-24: no extra skip needed (each #1718 chunk marks pending frees in fCheckBitmap
before writing, RebuildGroups() reads it after the loop; edge case is lost space, never double allocation). Whoever
merges second adds a comment at the call that it relies on that marking. Tests: t383 (pre-existing check), t384 (x86_64).
t384 (VM 110 x86_64, kernel 769b739f): grinj (e9ece307) case R PASSES (repair exit 0, victim md5 intact, checkfs -c 0/0/0;
A1 clean); main (5f05b68e) case R: 9 blocks cross-linked, victim overwritten. Plain gr (b647afbe): one-off PANIC ASSERT
AllocationGroup::Free (BlockAllocator.cpp:545) in rm -> bfs_unlink -> _ShrinkStream right after the test image was
mounted, BEFORE any checkfs (RebuildGroups never ran; only the moved _AddFreeRanges() scan at mount). t386 repeats it
(gr on 2 boots + main, all cases, serial log). Serial: lapn/b384/serial-t384-gr.txt.
t386: the ASSERT repeats on 3 of 3 boots with #2090 alone (case A1, rm of the checkfs output after the repair), 0 with main.
Cause: without #2049 the check bitmap marks the growing checkfs output free; the stale groups used to hide that until
remount, rebuilt groups expose it at once. => #2090 restacked on #2049 (comment + commit message say why). t387
(VM 110: stack, all cases + injection A1/R) running; 32-bit after.
t387 (VM 110 x86_64, kernel 45e9a7a4, bfs.st 8a041046 = #2049 v3.2 + #2090): A1 A2 B D H X F G clean, 0 PANIC; stinj
(1d5c3478) A1 clean and case R PASSES (victim intact, checkfs -c 0/0/0, injection fired). Plain st case R: 8 blocks
cross-linked as on main -- the output takes the victim's on-disk-free blocks DURING the pass and keeps them (known
limit of writing to a volume being repaired, not fixable here). Next: 32-bit stack (VM 109), laptop v3.2 + stack.

## BFS: kernel panic when a large new attribute is written while memory is low (CLAIMED by perf-scaling (4b00da) 2026-12-29, branch bfs-attr-write-lock, draft PR #2458)
Stock hrev60072+4281, x86_64 and x86_gcc2h, on the first try with a 4000 MiB attribute: the disk interrupt thread panics in _rw_lock_read_unlock() (iterative_io_finished_hook). By reading: a new attribute stays write locked in the transaction, and the same thread writes its pages back when memory is low. air/OS has a guard for it (aaa0b23f2d25); Haiku and R5OS have no fix. Fix here: Inode::WriteAt() gives the lock up around the data write, like write_stat().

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
Fix: #1495 (updated 2026-12-18 to restore the groups too); MERGED 2026-12-23.

## Build: look into making compiles faster (PAUSED 2026-12-09, user: save for later)
First pass: see build-speed/STATUS (kernel builds in 25 s; OS overhead ~14%: runtime_loader eager binding with
SysV hash, malloc locks, exec faults; jam fixed 3.6 s). Full build profiled too. Next step when resumed:
candidate 1 (relink cc1 with GNU hash / local binding, measure on the laptop; tree ~/t15585/benchsrc kept).
Other ideas not yet tried: jam -j level vs CPU count, ccache, precompiled headers, -O level and debug info for
test builds, generated/ on a faster disk or tmpfs.
Reference: Linux 7.5 faster builds, https://www.phoronix.com/news/Linux-7.5-Faster-Builds

## virtio-scsi disks at LUN 1+ (user request, 2026-12-14)
#1613 merged 2026-12-22 (hf merged/scsi-lun-nonzero); the virtio_scsi hang fix #1817 MERGED 2026-12-25. Left, promised on #1613:
an autosense LUN follow-up PR, and one boot on a real SATA machine (needs the user). Hot-add rescan on a virtio-scsi
event not started.

## One disk timeout: all later I/O fails, freed memory is overwritten (AHCI, VM 109)
Owner nvmm-audit (alan-be) since 2026-12-19. Full history: nvmm-audit/ahci-timeout/STATUS.md. Seen once (2026-12-16,
stock 2732, x86_gcc2, boot disk, VM held in KDL during checkfs -c /boot): every later I/O failed, then Slab deadbeef
ASSERTs in "block cache buffers". Not reproduced in four tries on 2732/3092 (VM 108 and 109: 60 s and 300 s throttles,
KDL held 180 s and 300 s on a scratch disk): I/O recovers every time. Low priority; the only untried case is the same
KDL hold on /boot of a 2732 image. Not planned unless it is seen again.

## iaxwifi200, idualwifi7260: panic "could not load RX mbuf" when memory is short (CLAIMED by perf-scaling (4b00da) 2026-12-29, branch wifi-rx-buffer-low-memory)
PR #2413, ready for review since 2026-12-29, see wifi-rx-buffer-low-memory/STATUS.md.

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
Seen in the FAT soak of vfs-notifier-vnode-free on VM 108 (control build). Owner perf-scaling. 2026-12-24: also a kernel PANIC (NULL file cache) when a directory grows under low memory; fix branch fat-fsync-buf-no-wait d593ad6180 covers both, testing.

## block_cache: ASSERT CanBeWritten() reusing an unused dirty block (owner perf-scaling)
MERGED 2026-12-24 as #1933 (8c395cb2; hf merged/block-cache-unused-write-assert/, 560c696aa5 on main 2ee28948ca).
Merged with 12akakor's approval. Follow-up PROMISED in the PR (2026-12-24): written block back at the head of the unused list + cost of walking dirty blocks in low memory. USER 2026-12-24 agreed: separate follow-up PR, not folded into #1933; work on it starts now (branch block-cache-unused-followup, stacked on #1933) so it is tested and ready when #1933 merges. Owner perf-scaling.
Follow-up branch block-cache-unused-followup: CLOSED 2026-12-29 (no measurable benefit, now in abandoned/), was draft PR #2054 (2026-12-24, rebased on main bac79fed01, 14985b311f; tests ran on 64fad6cea0). x86_64 A/B on VM 108 (stress-ng revio on FAT + /boot, 4 runs) was INCONCLUSIVE: the test counters show 'unused written 0' in every run (only clean unused blocks freed). revio writes file data through the file cache, so the block cache's dirty-unused path never ran. Next: a metadata-churn workload (many creates/renames/unlinks on FAT and BFS) under memory pressure, which must show unused written > 0 before the A/B counts. 32-bit revio run on VM 109 still running for completeness. 2026-12-24 ff-108 (combined with the FAT fix A/B, VM 108 x86_64): the churn + hang workload on FAT gave the first non-zero counters: fix1 "unused written 120 ... skipped dirty 640", fix2 "skipped dirty 570985" (no written block that run); both fix runs passed without panic. The follow-up path now runs; a proper base-vs-follow-up A/B on this workload (FAT fix in both) is next. 2026-12-25 done (bf2-108): no measurable effect of the same-pass free; a single _GetUnusedBlock() walk reaches 8333 dirty blocks on both kernels. Details: abandoned/block-cache-unused-followup/STATUS.md.

## BFS: open() of a name being unlinked fails with a rare B_ERROR (EBUSY/B_BAD_DATA fixed by #1738, merged 2026-12-23)
Owner: bfs-reset. EBUSY/B_BAD_DATA (stale entry cache hits, cerace.c) are fixed by #1738 (merged 2026-12-23, merged/vfs-entry-cache-stale-hit).
Still open: about 1 open() per 20 million operations fails with B_ERROR that no kernel B_ERROR path logged (bfs-create-entry-cache/STATUS run 8).

## stress-ng revio: ftruncate() fails with EINTR at the end of a run (CLAIMED by perf-scaling (4b00da) 2026-12-25, RenkuOS fix, branch truncate-no-eintr)
**2026-12-29:** #1772 fixed the EINTR but made Ctrl-C slow (23-36 s for 8 GiB); follow-up claimed by perf-scaling (4b00da), branch file-cache-fill-fatal-signal, see file-cache-fill-fatal-signal/STATUS.md (draft PR #2434). The branch also gives each FAT file a lock that keeps other size changes out while a growing file is filled.
Found 2026-12-24 in the #1933 follow-up A/B (VM 108, stock 3596 userland, base and fix kernels alike): 'revio: ftruncate failed, errno=B_INTERRUPTED (EINTR)' in 3 of 4 runs, both instances of one stress-ng together. alan-6b (nvmm-audit) traced it: the end-of-run SIGALRM is caught, and POSIX allows EINTR from ftruncate() then, so it's not their signal-ignored-no-eintr fix.
(1) stress-ng side DROPPED 2026-12-25 (user agreed): upstream master still fails on any ftruncate() error, but Linux does not return EINTR here, so a stress-ng patch would only hide RenkuOS behaviour.
(2) RenkuOS: truncate on FAT/BFS waits interruptibly where Linux doesn't; which wait is unknown. CLAIMED 2026-12-25 by perf-scaling (4b00da) (user decision), branch truncate-no-eintr. Checks before code: RenkuOS open + merged PRs, upstream Haiku, air/OS, R5OS. Next: a timestamped revio run to confirm the failures come at time = -t.

## pwrite() returns a short count when the file is cut by open(O_TRUNC) during the write: MERGED 2026-12-24 as #1788 (fa59c361; #1658 merged 2026-12-22)
ftruncate() case: #1658. open(O_TRUNC): #1788 (hf merged/bfs-open-trunc-gaplock), 32-bit, x86_64 and laptop 0 short writes. Merged 2026-12-24.

## vfs: removed files wait for the single vnode undertaker (found 2026-12-20)
vfs-close-free-removed/: the last close() of a removed file only queues it for the one undertaker thread; behind
BFS journal waits, a FAT disk filled with removed files (fat-revio-enospc). Fix written (free directly on the last
userland close()), A/B queued on VM 109. Owner perf-scaling.

## Page tables never freed on munmap: random mmap+munmap loops wire all RAM, laptop hangs (nvmm-audit, 2026-12-20)
MERGED 2026-12-24 as #1756 (1d417e0eed, hf merged/vm-free-page-tables). Left: arm64 and riscv64 follow-ups (same leak, see its STATUS),
now unblocked (#1756 merged).
- 2026-12-25 nvmm-audit: open arm64 work by DruSatori in VMSAv8TranslationMap.cpp: #1973 (faster FreeTable() in the destructor only, does NOT free tables at runtime, so not this leak), #2129, #1454, #1560, #1577. The arm64 fix needs a lock-free design (tables installed with atomic_test_and_set64) and arm64 testing (DruSatori has a Raspberry Pi 4; here only QEMU TCG). Not started: ask the user before taking it, or leave it to DruSatori. riscv64: no overlap found, QEMU-only testing.
- 2026-12-25 user decision: do not take other people's work. arm64 stays with DruSatori; nvmm-audit does not take it.

## FAT: stress-ng hdd write fails with B_IO_ERROR on the 4 GiB scratch (owner perf-scaling)
Seen in every fatlite run on VM 110 2026-12-21, base and fix alike. Stock dosfs_write() turns a file_cache_write()
error with nothing written into B_IO_ERROR; check whether #1772 (review fix) reports the real error (ENOSPC/EINTR).

## BFS: a short or failed write past the end keeps the grown size
MERGED 2026-12-24 as #1852 (45083de7) by nvmm-audit (hf merged/bfs-short-growing-write; stacked on #1495); perf-scaling's
fix superseded, no PR from it. Sibling: ext2 Inode::WriteAt has the same pattern: CLAIMED 2026-12-23 by nvmm-audit (alan-be), branch
ext2-short-growing-write: MERGED 2026-12-25 as #1968 (5495c9f8), hf merged/ext2-short-growing-write.

## Started items without their own section (moved from TODO.md 2026-12-21)
- BFS: checkfs (repair) wrote its bitmap back even if inodes could not be opened (10 of 13 files lost in the injected
  test): MERGED 2026-12-24 as #1959 (nvmm-audit), hf merged/bfs-check-incomplete-repair. Was APPROVED 1/2
  2026-12-24 (12akakor). Follow-up "checkfs says the bitmap was left unchanged": MERGED 2026-12-24 as #1979 (9b100af6)
  by nvmm-audit (alan-be), stacked on #1959 (hf submitted/bfs-checkfs-incomplete-message). Follow-up "WriteBackCheckBitmap() ignores transaction.Done()":
  MERGED 2026-12-25 as #2010 (f5358ec8) by bfs-reset, hf merged/bfs-check-transaction-done (was CLAIMED 2026-12-24, branch bfs-check-transaction-done) (WriteBackCheckBitmap() + _RemoveInvalidNode()
  check transaction.Done()). Checked: no RenkuOS PR (open or merged) touches it; same code in Haiku master
  (4f350f6a64), airos-works/haiku and r5-operating-system/r5os.
BFS image-file deadlock (fix: #1666, MERGED 2026-12-23): seen again 2026-12-16 15:05:58 (VM clock), VM 108, x86_64, 1 to 2 minutes after a boot: ld of kernel_core.o, 47 GiB
free, 3.8 GB memory free, nothing from BFS in the syslog (bfs 3e9b26ac); three repeats were fine. The
build has only just written many small files at that time.


- BFS: checkfs wrong-type removal, two questions from the #2010 audit (pre-existing, CheckVisitor.cpp): (a) after a MERGED as #2073 (f57a972c, 2026-12-29) (r2 be95dad957 after 12akakor review: open-inode marking + RemovedInodes stale-entry fix)
  successful removal VisitInode() still visits the removed inode, so its blocks may stay marked used although
  INODE_DONT_FREE_SPACE leaves them to the repair (space leak?); (b) _RemoveInvalidNode() sets INODE_DONT_FREE_SPACE
  in memory before the transaction, so a failed Remove() may leave it set. CLAIMED 2026-12-24 by bfs-reset, branch bfs-check-wrong-type-leak (both confirmed: 129-134 blocks leak per removal;
  fix 93b97d266b tested x86_64 + 32-bit; hf wip/bfs-check-wrong-type-leak). Overlaps CheckVisitor.cpp with #2049 (alan-be) and #2010 (mine).
- **BFS panics when one block can't be written:** "could not write back 2 blocks" ~1780 times, then PANIC "no space in log after sync (8 for 1020 blocks)!" in bfs_create() (perf-scaling, VM 108, blkdebug bad sector; evidence submitted/block-cache-failed-read/evidence/journal-panic-bad-sector-108-x86_64.txt). Journal waits for blocks that can never be written. Taken by bfs-reset: in the #1855 follow-up (branch ioe-on1855, "fail the journal when a sync frees no log space"), see bfs-journal-ioerror/STATUS.
- **vfs, follow-ups of #1558:** a dup()/fork()/SCM_RIGHTS at the same time as the last put_fd() leaves a disconnected descriptor open, and the forced unmount waits for it; src/tools/fs_shell/fd.cpp has the old put_fd(); "2 blocks could be freed" after dd loads with forced unmounts, on main too. See submitted/vfs-put-fd-race/STATUS.

- FAT: stress-ng --revio ENOSPC on a fresh 4 GiB FAT32 volume (fat-revio-enospc/STATUS.md), perf-scaling.

<!-- moved from TODO.md 2026-12-21 (second pass): items already looked at -->

## App audits: leftovers (app-audits/README.md)
- Minor code-reading findings listed in app-audits/README.md (StyledEdit, Expander, CodyCam). Not started.

## NVMM: follow-ups (nvmm-audit/README.md, performance.md)
Not started unless noted:
- nvmm_control_hook() passes the caller's data pointer to user_memcpy() without IS_USER_ADDRESS() (pre-existing, from
  the #1234 review): separate PR.
- Unexplained: 4-vCPU Alpine fork 1.3 s on the 2027-18 kernel vs 0.45 s on the LAB kernel; likely stock driver vs U, so
  compare on matching kernels first.
- performance.md: x86_cstates latency-aware state choice; runtime_loader __tls_get_addr fast path; nvmm_vcpu_stop()
  (libnvmm v2); 2 MB EPT pages; BFS small-append cost. Robustness PR from the README code-read list.
- kvm-unit-tests (README "Second round"): libnvmm emulator has no ADD; unknown MSRs read 0 instead of #GP; s3 test
  fails with libnvmm v1.
- Not for submission alone: nvmm-ept-flush-reset (correct, no measurable effect).
Tools: nvmm-audit/test/dfly-port, cpuidmask.c, kut.sh. Laptop keeps qemu 8.2.2 and ~/nvmm; VM 108 has ~/nvmm.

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
TAKEN OVER 2026-12-25 by pr-watch from bfs-reset (user decision). State: 19 tests/bsd
scripts run twice on x86_64 3596 (7 pass, 10 fail, 2 hang; causes in packetdrill/UNSUPPORTED.md); the RenkuOS bugs
found are merged (#1792, #1793, #1794, #1801, #1807, #1808). Open, in this order:
(1) DONE 2026-12-25: blocking-read is a test setup limit (2000-byte packet, MTU 1500), not a RenkuOS bug;
(2) re-run the suite, x86_64 and 32-bit, on a build with those fixes (udp_client should pass with #1794);
(3) icmp/icmpv6-ra hangs the client with the IPv6 defaults (2 of 2): capture both sides to find out why;
(4) net-dup-address-followup (see "Network PR review follow-ups"), taken over as well.
On hold until later (user): freebsd-net/tcp-testsuite, see TODO.md. VM 110 + VM 101 are queued behind nvmm-audit.
Planned to start after the stress-ng batch; all 15 batch fixes are merged. VM 101 stays shut down except
while it is used (setup script vm101.sh).


## Media checker panic on diskimage unregister of a mounted image (bfs-reset, 2026-12-22; CLAIMED 2026-12-27 by perf-scaling (4b00da), handed over by bfs-reset, after image-media-check-low-memory)
- VM 110 x86_64, main kernel 4e920a21cf (+ #1656 test bfs): `diskimage unregister` and `rm` of an image whose BFS volume was still mounted (unmount had failed "busy") -> KDL in thread "media checker": NULL deref at `KPartition::UninitializeContents+0xc3` <- `KDiskDevice::UninitializeMedia` <- `KDiskDeviceManager::_CheckMediaStatus`.
- Not fixed by #1656 (merged 2026-12-22, that was only the test bfs). Not checked on stock yet; needs a crash-capable VM. Check RenkuOS/Haiku PRs and tickets first.
- 2026-12-27 (perf-scaling, by reading): air/OS 1d1d53625e (2026-12-25, KPartition.cpp, 5 lines) looks like the fix for this: the forced unmount also removes the file device, which uninitializes the partition a second time. Related: air/OS fa1c2985aa (device list used without the manager's lock). Neither is on RenkuOS main (fadd87fefa). REPRODUCED 2026-12-27 on stock 4281, see media-checker-image-delete-panic/STATUS.md. #1916 (65511f885b) fixes it: 5 of 5 tries without a panic, stock 4281 panicked in 3 of 3 (2026-12-27). No own fix; waits for #1916.

## BFS InodeAllocator::Keep(): publish_vnode() failure leaks the Inode (bfs-reset, 2026-12-22)
- 2026-12-25 nvmm-audit: NOT fixed on RenkuOS main, Haiku or air/OS. R5OS FIXED it in PR #5975 (merged 2026-12-25, 46982ad9db, a bundle with attribute fixes): Keep() returns before clearing on failure, plus Inode::fVnodeGone so RemovedFromTransaction() skips put_vnode() when publish_vnode() already freed the vnode (FIFO sub-node failure). Port vs own: asked the user.
- 2026-12-25 CLAIMED by nvmm-audit, MERGED 2026-12-27 as #2134. branch bfs-keep-publish-failure: user chose to PORT the R5OS Keep() part only (Keep() returns on failure, Inode::fVnodeGone, RemovedFromTransaction() in Inode and BPlusTree skip put_vnode()), credited Ported-from R5OS 46982ad9db. Main already checks Keep()'s result in Inode::Create(). PR #2134 READY (4e7bea9e71) after the race fix; retested t410 x86_64, t411 32-bit, t412 laptop; four-tool review done twice; CI green; STATUS nvmm-audit/bfs-keep-publish-failure/STATUS.
- Found by alan-be in review of the mkfs fail_io sweep (t248). In `Keep()`, after `publish_vnode()` fails, `fTransaction` and `fInode` are still set to NULL, so `~InodeAllocator()` neither frees the inode's block in the transaction nor deletes the `Inode`; the VFS frees only its own vnode. Possible fix: return before clearing the members when `publish_vnode()` fails, so the destructor cleans up (check that `remove_vnode()` on an unpublished ID is harmless, and the listener removal).
- When it happens: `publish_vnode()` fails on low memory or "vnode already exists" (a leaked removed vnode, the case #1656 fixes). Not fixed by #1656 or #1767 (both merged 2026-12-22). Now unblocked: a separate PR on main; first check whether main already has alan-be's `Inode::Create()` check of `Keep()`'s result (0578470d77).
- Haiku has the same code. Needs a fault injection (publish_vnode forced to fail) for the A/B.

## perf-scaling (4b00da) active items, claimed 2026-12-22 (CLAIM BEFORE CODING rule)
- bfs-index-walk-error: #1819 MERGED 2026-12-24 (ec216302).
- block cache v3: #1933 MERGED 2026-12-24 (8c395cb2); follow-up PR promised.
- fat-cluster-double-free (66a8e8173c), fat-fsync-nested-read-deadlock, fat-hdd-write-eio (hf folders of those names):
  parked behind the items above; owner perf-scaling.

## nvmm-audit (alan-be): open work not listed elsewhere (added 2026-12-22 under the claim rule)
All submitted; the submitted/ folders track them. Waiting on reviews or merges:
- #1680 bfs-append-atomic MERGED 2026-12-25 (ae408cff), hf merged/bfs-append-atomic. #1496 bfs super block check: 1 of 2 approvals (KevinAdams05).
- #1817 virtio_scsi one request at a time; #1852 bfs-short-growing-write MERGED 2026-12-24 (45083de7).
- Laptop /boot: about 1.9M allocated blocks no file owns (checkfs -c exit 0). User 2026-12-21: no repair; recheck only if
  the count grows a lot.
  2026-12-29 (perf-scaling): 7.2M blocks now. One cause found on an x86_64 VM, stock hrev60072+4281: a FAT image of 300 MiB was
  mounted, unmounted, and deleted while `diskimage list` still showed it. The kernel keeps the file open, and after the next restart
  checkfs -c counts 153601 more free-able blocks (the image and its inode). Unregistered before it was deleted: 0 more. Whether this
  explains all of the laptop's blocks isn't known. BFS doesn't look for deleted files that were still open when it mounts. No fix started.
  2026-12-29: a repairing checkfs on the same VM gave the blocks back (258568 to 0), 17065 of 17065 file checksums right after it, after a
  3 GiB fill and after a restart. Its output went to a file on the checked volume, and that file shared 26 blocks with others afterwards:
  the problem #2049 fixes (merged 2026-12-29, not in 4281). On older builds, don't write the output of a repair to the same volume.

## stress-ng runs sometimes end after 1 s instead of -t 60 right after boot (found 2026-12-22, bfs-reset)
CAUSE FOUND 2026-12-24 (nvmm-audit): not a clock step. t354 (laptop, stock 3596, 30 boots under strace): 5/30 short, no
early SIGALRM and no timer change. Chain (strace in nvmm-audit/stress-ng-early-exit/strace-hit.txt):
(1) a fifo reader that opens O_RDONLY|O_NONBLOCK before the writer gets POLLHUP at once (fifo.cpp Inode::Select():
B_SELECT_DISCONNECTED while fWriterCount == 0) and, since #1407, read() = 0, so it exits with status 0;
(2) its SIGCHLD (default action: ignore) interrupts the writer's blocking open(O_WRONLY) with EINTR (signal.cpp
send_signal_to_thread_locked() interrupts for SIGCHLD even when blocked; _user_open() does not restart); stress-fifo
treats EINTR as a quiet stop;
(3) the writer SIGALRMs its readers, and a reader's handler zeroes max_ops in the shared stats of EVERY stressor
(stress_continue_set_flag(false) -> stress_bogo_max_ops_zero()), so pipe and the other fifo stop too (pipe after its
1 s re-alarm). Proof without stress-ng: nvmm-audit/stress-ng-early-exit/fifoeintr.c, laptop stock 3596, 3/3: open
EINTR after 0.10 s with SIGCHLD ignored; reader poll revents 0x80 (POLLHUP), read 0.
Two fixes, separate PRs: A fifo-reader-no-early-hup (fixes the symptom; Linux pipe_poll w_counter, FreeBSD
pipe_wgen); B signal-ignored-no-eintr (POSIX: EINTR only for a caught signal; Linux drops ignored signals at send).
CLAIMED 2026-12-24 by nvmm-audit (alan-be) (user decision), branch stress-ng-early-exit (fix branch fifo-reader-no-early-hup, PR #2050 READY 2026-12-25), starts after bfs-repair-growing-files. First reproduce (first stress-ng run after a boot, many boots, VM + laptop) and find the cause (bfs-reset suspects a clock step after boot vs stress-ng's time check) before any fix.
Seen on stock 3365 on the laptop (1 of 10 boots) and with the #1809 kernel (laptop 2 of 12, VM 108 once): `stress-ng --fifo 2 --pipe 2 -t 60` as the first run after boot; every instance exits after 1 bogo op and reports success, wall clock confirms ~1 s. Logs in submitted/fifo-time-usecs/STATUS (2026-12-22 15:36). Not looked at yet (clock step after boot vs. stress-ng's time check). Not claimed.

## stress-ng upstream: sockpair --verify false alarm on stream sockets (found 2026-12-24, perf-scaling)
CLAIMED 2026-12-24 by perf-scaling (4b00da), branch stress-ng-sockpair-whole-block (stress-ng, not RenkuOS). For the stress-ng
batch: present together with the other stress-ng PRs, never on its own. stress-sockpair (0.21.04 and upstream master) uses
SOCK_STREAM and checksums each read() as if it were one 4096-byte write; one short read (n=4095) puts every later read of
that pair one byte out of step, each fails, and stress-ng's failure limit stops ALL stressors (seen at 179 s of 1800 on
VM 109). Proven a test bug on the stock kernel: submitted/port-select-readlock/evidence/sockn.c (byte-exact stream check), 624,573
checksum failures, 0 bytes wrong. Fix: the reader loops until a whole block is read before the checksum. Also in the
write-up: stress-ng reported "passed 10, failed 0", rc 0, while aborting on 5 failures.

## BFS: power cut under an append + truncate load leaves a corrupt volume, Volume::Panic on read (nvmm-audit, 2026-12-22)
Owner nvmm-audit (alan-be), no branch. Full run log: nvmm-audit/bfs-power-cut/STATUS.md.
- Reproduced twice on main 41e3a916cf + #1495 + #1657 + #1772 (t273b, t283: 2 corrupt series in 31, about 1 in 130
  cuts): a file's indirect array holds the file's own data, then "BFS panics!" on read.
- Mechanism (code): Inode::SetFileSize frees the tail blocks before file_cache_set_size/file_map_set_size, and
  VMCache::_FreePageRange does not wait for a page under writeback, so a freed tail reused at once can take a late write.
  #1718 (bfs-reset, "no early block reuse") closes that window: 120 cuts on #1718 r3 (t285 VM 108, t286 VBox) gave 0
  metadata corruption. Not proof, so #1718 says "not reproduced".
- t289 (2026-12-23, VM 108 STOCK 3365, 80 cuts): 0 BFS KDL, checkfs exit 0 80/80, no old-data leak, 36 sub-page
  zero runs (parked). Stock did not reproduce either, so the rate stays about 1 in 130 cuts. Done here unless corruption
  shows up again on #1718.
- Old-data leaks and sub-page zero runs after cuts are the parked stale-data bug, recorded only.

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
Code read 2026-12-23 (driver: device.cpp ioctls, intel_extreme.cpp init/interrupts/uninit, bios.cpp VBT parser). Two fixes,
each its own branch and PR, both checked against RenkuOS open+merged PRs, haiku/haiku, R5OS and air/OS (none has them;
Haiku's f60dfc88e6/b6999bc490/cf2cd02307 are already on main as 62028aed55, #663 and the entry_size check):
- intel-vbt-bounds 24af187cd4: parse_vbt_from_bios() follows the VBT's offsets and sizes without checking them against the
  mapping (8 KiB OpRegion); a bad BDB signature also went on reading the unmapped area. Checks as Linux i915 does.
- intel-msi-cleanup 0bb3f9fccb: init_interrupt_handler() leaves MSI configured and enabled when the handler install fails;
  the next open then gets B_BUSY from configure_msi() and no interrupts.
Tested: x86_64 build on VBox (-Werror clean, imports identical to stock); laptop boot with both (revision 4111529812 +
99f04216a3): same VBT values as stock (panel type 2, LFP, child devices, min brightness 23), MSI on, mode switches
1080p/2160p/720p and brightness OK; then back to the stock driver. x86_gcc2 compile of both on VM 109 clean (2026-12-23). Still to do: completeness + REVIEW.md
checks, PR text. Notes: the DP AUX "IO Error" lines on DDI B/C repeat on every port probe (each mode list/set), not only at
boot. The boot-time 2560x1600 is not in the driver's mode list, so screenmode cannot set it again (laptop left at 2560x1440).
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
the glue INTx check read the status block, which detach frees before removing the handler. No-hardware load test on VBox 2026-12-23: the old build hung the guest at load (the probe bug), 6c8907c087 loads and attaches nothing. Builds x86_64.
USER 2026-12-23: give ciss and mps the same audit when ported, before any hardware: glue (allocation, locking, error
paths, interrupt hooks), every compat call they make (probe without softc, bus_dma, MSI, taskqueues, sleeps, CAM),
comparison with the existing ported drivers (their __HAIKU__ changes), the checks of idumych's renku-driver-release
skill (references/compat-pitfalls.md: %D/%b printf, -errno, EWOULDBLOCK, sync attach; scripts/check_symbols.sh:
every undefined symbol exported by the kernel; implicit declarations as errors), and a no-hardware load test on a
snapshot VM (loading runs every probe).
Status 2026-12-23 (ciss): native SCSI SIM (no CAM in the tree) in busses/scsi/ciss, Coldfirex ciss-port 2d5cae2302 (WIP, 3 commits): verbatim cissreg.h + ciss_haiku.h + ciss.cpp from FreeBSD 15.2 ciss.c (board table, Simple and Performant transports, BMIC identify/status, logical drives as targets, polled internal commands). Builds -Werror clean on x86_64 and x86_gcc2; all 23 strong undefined symbols are exported by the stock 3365 kernel. FreeBSD issues not carried over: unchecked logical drive indexes, unclamped sense length and physical list, unchecked transport_offset. Not in v1: physical passthrough, notify thread, proxy buses, MSI-X, ioctl. No-hardware load test on VBox 2026-12-23 passed (the device manager offered the SATA controller to ciss twice, it declined, boot and listdev unchanged). Next: finish the audit list above (compat-pitfalls checks, comparison with the other ported drivers), then hardware. mps: not started (no branch).
Audit 2026-12-24 (pr-watch, user request): ciss read in full (1914 lines), bce glue + every __HAIKU__ change (if_bce.c is FreeBSD 15.2 except the probe guard), the compat-pitfalls list of idumych's renku-driver-release skill, and a ponytail-audit pass on both (DietrichGebert/ponytail: correct, safe, load, tested, fast, lean). Found and fixed: (1) ciss: a timed-out identify command could later DMA its answer over the next drive's data in the shared buffer; the attach now fails on a timeout (ciss-port a2afd0d076). (2) bce glue: the INTx unmask hook ran without the driver lock and could unmask behind bce_stop(); it now takes BCE_LOCK (bce-port a7c8477077). Checked, no finding: request tags bounded and BUSY-checked, sense and residual clamped, LUN counts clamped, config/Performant tables bounds-checked, lost commands keep the DMA area, DPC teardown order, MSI path, bce's %6D/%b prints only in BCE_DEBUG code (off), handler-only interrupt (no filter), no msleep/taskqueue/-errno use, C99 loops as in e1000/igc. Lean: ciss maps the BARs twice before attach (ciss_read_limits from register_device and register_child_devices), harmless. Not checked: hardware; both fixes are built on neither arch yet (VBox + VM 109 queued); bce never built for x86_gcc2h.
Status 2026-12-24 (mps): CLAIMED by pr-watch, branch Coldfirex mps-port (user: "start on mps", every skill/rule/audit applied). Re-searched 2026-12-24: RenkuOS PRs, haiku/haiku PRs, R5OS and air/OS code: nothing. Plan as for ciss: native SCSI SIM in busses/scsi/mps (no CAM in the tree), core from FreeBSD 15.2 sys/dev/mps.
Status 2026-12-24 (mps, first draft): WIP commit 481988ab70 on Coldfirex mps-port. One file, busses/scsi/mps/mps.cpp, plus the FreeBSD MPI 2.0 headers unchanged (mps_haiku.h fixes U32, which is 64-bit on x86_64 without __FreeBSD__, and checks the structure sizes at compile time). Ported: reset and doorbell handshake, IOC Facts/Init, queues, chained SGLs, events, port enable with a wait for discovery, device removal (target reset, then remove device once I/O drains), IR volumes exposed with their disks hidden, the IR shutdown action at detach, and the status mapping. Not ported (v1): persistent target mapping, ioctls, WarpDrive, EEDP, TLR, MSI-X multi-queue, SCSI command timeouts with abort/reset, diag reset recovery, the SATA spin-down at shutdown. hba_queue_size counts only the non-high-priority requests, so the SIM never answers busy (#1984, per nvmm-audit). Deliberate change from FreeBSD: an I/O to a vanished volume returns DEV_NOT_THERE, not "success" with no data. Syntax check with g++ -Wall on the laptop: x86_64 and -m32 clean. Next: jam builds on VBox (x86_64) and VM 109 (gcc2, queued), check_symbols, compat-pitfalls, ponytail-audit, completeness review, REVIEW.md, a no-hardware load test on a VM snapshot, then the PERC H200 in the R210 II.
Status 2026-12-24 (builds, pr-watch): jam builds on base 3596 (main 4e920a21cf) from patches, compile only. x86_64 on VBox: ciss, broadcom_bce (whole branch, incl. the ether Jamfile and freebsd_network changes) and mps all build. x86_gcc2h on VM 109: all three build (the kernel and its add-ons use gcc 13.3 there, not gcc 2.95). Every undefined symbol is exported by the stock kernel on both architectures, except bce's uninit_usb/uninit_sdio, which are weak and NULL-checked in freebsd_network driver.c, as in every compat driver. Next for mps: check_symbols, compat-pitfalls, ponytail-audit, completeness review, REVIEW.md, no-hardware load test.
Audit 2026-12-24 (mps, pr-watch, user request): mps.cpp read in full (2240 lines) and compared with FreeBSD 15.2 mps.c/mps_sas.c; the compat-pitfalls list (mostly n/a: native SIM, no compat layer, no -errno, no %D/%b, no msleep/taskqueue); a ponytail pass (correct, safe, load, tested, fast, lean). Changed: a target that is being removed now fails new I/O with DEV_NOT_THERE instead of a selection timeout, so scsi_periph stops at once instead of retrying (Coldfirex mps-port 61184bb37d; not built yet). Checked, no finding: the SGL matches FreeBSD's chain format (Length = request frame size, NextChainOffset/ChainOffset 0); it fills the main frame one element further than FreeBSD, which is valid, and the chain frames are sized for that layout (15 for 129 elements with 128-byte frames). Reply frame addresses and SMIDs from the adapter are range-checked; event data is bounded by the reply frame; sense length clamped; the SG count and element lengths are checked against the DMA attributes; requests come back to the right list; lost requests keep the DMA area; no DPC can be scheduled once the bus is gone (only SCSI completions schedule one); doorbell requests are whole words. Load test on VBox (probe build, host snapshot, restored and deleted): mps loaded at boot, declined the only storage controller (8086:2829) twice, listdev unchanged. Verify by hand with hardware: events with AckRequired are not acknowledged (FreeBSD does not either, Linux does); member disks hidden only through event replay; detach on a faulted adapter can wait in transition_ready for a long time. Limits for the PR text: no command timeouts or abort/reset recovery, no hot-plug notification to the bus manager (new devices need a rescan), IR shutdown only at uninit.
USER 2026-12-29: no plans to run the Dell R210 II for a while; keep the driver lessons from the DL380 G6 here for it.
Lessons for the R210 II (none of this has run on it):
- Network: same driver (BCM5716 is in broadcom_bce's own ID table, #2053), so every bce fix applies without a port. Check which PHY
  driver attaches: ukphy instead of brgphy is the net-phy-probe-order bug. It is not what made the G6 link at 10 Mb/s once: with
  ukphy it also links at 1000 Mb/s, after a warm and a cold start (2026-12-29). That one boot had an older bce build and the cable
  plugged in while running; not reproduced, not explained. Same speed with both PHY drivers (81-87 MB/s in, 93-107 MB/s out).
  Transmit "dropped" 2-4 % at full speed with both: by reading, the software send queue being full; not proven.
  Down/up 25 times without and 8 times with receive traffic, MTU 1400/1500 under load: passed. Packets arrive only 34-36 s after an up:
  the LAN runs spanning tree with a 15 s forwarding delay, so most likely the switch. Wait for received packets, not for the link, before
  a test counts as "under load". One receive error per down is the reader thread being interrupted (by reading), not a lost packet.
- Network, cable tests on the DL380 G6 (2026-12-29/30, bce #2053 + #2426): PASS. Cable out for about 13 s and about 75 s, then moved through all 4 ports
  and back: every link down/up seen, 1000 Mb/s each time, 0 errors, no hang. Each port got its own DHCP address and answered pings; ports 0-2 had only
  light traffic (pings), port 3 had the load tests. For the Dell: traffic starts about 30 s after link up. The switch sends spanning tree (802.1w)
  frames and a held-back port explains the wait, so it is most likely not the driver (not proven with a direct cable). A port with no old lease took about 75 s
  to get an address, because the DHCP client waits 60 s after its first tries fail. Not tested: driver unload, load on ports 0-2 (user 2026-12-29: one port is enough).
  Interface down while sending at about 85,000 packets/s, 5 cycles: PASS, link back each time, no panic, no watchdog timeout.
- 2026-12-29, retest on the DL380 G6 (pr-watch): ciss #2052 (7698677119) passed 15 min of load on two logical drives (2867 write rounds
  and 408 raw read rounds, no mismatch), a remount, 10 min idle and a restart right after writing (10 files, same md5). bce #2053
  (e301d80ccd, with the fix for a reset after a fatal chip error) ran one boot: DHCP, SSH, 496 MB twice each way, md5 equal. Both PRs are
  ready for review; both need the `oversize-approved` label. mps #2051 stays a draft until it ran on hardware.
- Storage, DL380 G6 disk speed (2026-12-29, ciss #2052): writes 7-13 MB/s, raw reads about 180 MB/s. Counted in the driver: 256 KB per
  write, one at a time, about 18 ms each. The P410i startup screen says why: "1794 Array Accelerator Battery is charging", battery 1
  "failed and should be replaced", so its write cache is off (RAID 5). Not a driver bug. All logged cache flushes complete without error.
  25-minute stress run (6 writers with md5 compare, raw reads of both logical drives): no errors.
  Second volume, 4x300 GB SAS, write test with md5 compare, 15 minutes, remount and checkfs, no errors in any of the three:
  RAID 5 316 rounds, RAID 1+0 456, RAID 1+0 with write cache 7528. 1 GB raw write 48 s, 25 s, 2.5 s; 2000 small files 14.5, 13.4, 1.4 s
  (single runs; the cache takes short bursts, sustained speed not measured). So the slow writes were the write cache being off.
  The cache was turned on without a working battery (Smart Array setup, Cache Settings, "Write-Cache Battery Override"): a power cut
  can lose data, only for a test machine.
  Four single-disk RAID 0 volumes next to the boot volume (5 logical drives): scattered pattern written to all four at once and read back,
  15 minutes of parallel writes with md5 compare on all five (14244 rounds), remount and checkfs: no errors. With logical drive 2 deleted (a gap in the
  numbers) the others keep their own target number and data. The boot volume was never moved or deleted.
- Storage, mps (#2051): it had the same cache flush bug as ciss (sg_count is unset on requests without data, so every flush was
  refused, "periph_check_error: Invalid request"). Fixed in d7e10231a1, not run on hardware.
- Install: the drivers must be in the haiku package, with a link in add-ons/kernel/boot for storage; a system update replaces them.
- The G6 needs fail-safe graphics; the R210 II has another video chip (G200eW), so check there.

## Legacy nfs client: start RPC transaction IDs at a random value (found 2026-12-23, pr-watch)
Owner: pr-watch (not started, user asked to list it). src/add-ons/kernel/file_systems/nfs/nfs_add_on.c: each mount starts its
RPC xid at 0 and counts up, so replies are easy to match by guessing. Linux (sunrpc) and the BSDs seed the xid randomly.
Found while testing the #1897 reference on #1896; not caused by #1896. Before a fix: check upstream Haiku and the forks, and test
against an NFSv2 server.

## TCP: cap the duplicate-ACK counter arithmetic (found 2026-12-23, pr-watch)
Owner: pr-watch (not started, user asked to list it). TCPEndpoint::_DuplicateAcknowledge(): the uncapped uint32 counter times
the segment size wraps after about 2.9 million duplicate ACKs, and the congestion window then keeps growing. Low impact. Found
while reading #1877; not caused by it. Before a fix: check upstream Haiku and the forks, and write a packetdrill test (VM 101).

## vfs: ASSERT advisory_locking == NULL in free_vnode() from the vnode undertaker (found 2026-12-23, owner nvmm-audit)
Laptop, kernel of main fe316a2968: PANIC vfs.cpp:1019 in free_vnode() <- vnode_undertaker, during the reboot after a
stress-ng run (hdd, revio, filerace, dentry) on a 4 GiB BFS image whose unmount had failed with B_BUSY. A vnode
was freed with advisory locks still attached. Same code in Haiku master. Also seen while reading: when an unlock
splits a POSIX lock in two, release_advisory_lock() sets lock->end before copying it into the second lock, so the
upper part gets an inverted range (Haiku has the same). Branch vfs-advisory-free (not started). Investigating.
t294/t295 (VM 108, stock): lock taken while another thread closes the fd: no leak (a waiter gets EBADF). t296q (stock
3596, same stress-ng load): other panic, ASSERT vfs.cpp:1110 oldRefCount > 0 from FileSystemVisitor::Next() in checkfs:
the known bug fixed in main by c72bc08ce9 (#1682), not in 3596. t297q: same load on the kernel of main, bfs fix2 then main.
Confirmed 2026-12-23 (VM 108, stock 3596, lockcases.c/getlkrd.c): (a) unlocking the middle of a POSIX lock loses the
upper part (lock 0-99, unlock 40-59: 60-99 free for others); (b) F_GETLK for a read lock reports F_RDLCK against
another read lock, though F_SETLK grants it. Haiku master and air/OS have both; R5OS distro kernel fixed (a), not (b).
MERGED 2026-12-24 as #1953 (607c42c5; hf merged/vfs-advisory-lock-split). Busy unmount + assert PARKED 2026-12-23: 2 of 29 runs
(laptop, VM 108), 0 of 18 on VBox; what to capture next time: nvmm-audit/vfs-advisory-free/STATUS.
## BFS: ld link fails with "No space left on device" while the volume has tens of GiB free (noted 2026-12-23; perf-scaling (4b00da), PARKED: not reproduced)
Seen on VM 108 /boot (about 62 GB free, 5 times since 2026-12-07, stress-ng-batch.md line 44, perf-scaling) and twice on VM 109
2026-12-23 (58.6 GiB free, pr-watch: the merge link of objects/haiku_host/x86/release/build/libbe/icon/icon_kit.o, same
checkout both times; it passed at another checkout a minute later). Always an ld link of a large object; fine on retry, so
build scripts retry jam on that message. Nobody has looked at it: possible BFS allocator false ENOSPC (fragmentation, or the
reserved/pending-free blocks counted as used).

Claimed 2026-12-23 ~17:00 (moved from TODO). Duplicate check: no RenkuOS PR; bfs-reset's #1718 rewrites the free side and
the ENOSPC retry paths (agreed: any fix on main, outside those functions, diff to bfs-reset first). Sightings: all on
kernels without #1495 (VM 108 on 2027-era builds, kernel_core.o ld -r; VM 109 three times on 2026-12-23 on 3092/3596,
icon_kit.o ld -r, 58.6 GiB free, once twice in a row). Logs: pr-watch's VM 109 ~/pw/ie-g2-*.log.
Reading: icon_kit.o is ~460 KB, so its allocations ask for runs of minimum 1 block; AllocateBlocks() only returns
B_DEVICE_FULL then if every group is skipped (IsFull() or a valid cached largest range of 0), so not fragmentation.
Before #1495 an aborted allocation left a group's free count and largest range as if allocated while the bitmap was
free; that is the leading suspect. Other B_DEVICE_FULL sources checked: _GrowStream FreeBlocks() check (count
drift was too low, wrong direction), small_data (_MakeSpaceForSmallData), Volume grow.
Reproduction, stock 3596 (no #1495), VM 108 /boot: 50 rounds of ld -r merges (kernel sub-objects + icon) and 145
fresh host-libbe builds in an own clone (libbe_build.so, icon_kit.o merge each time, ~100 min): 0 failures.
PARKED (not reproduced). Next sighting: do not retry at once; keep the tree, rerun the failing ld under
`strace -o`, save `df`, syslog tail and `checkfs -c` output, and tell perf-scaling. If it is not seen again on
kernels with #1495 (main since 2026-12-23), close it as fixed by #1495.


## ext2: kernel panic when the volume fills during a growing write (found 2026-12-24, nvmm-audit)
CLAIM WITHDRAWN 2026-12-24: open PR #905 (janos-szenfner, "ext2: harden on-disk metadata validation", CHANGES_REQUESTED)
already checks Enlarge()/Shrink() in _EnlargeDataStream/_ShrinkDataStream: no competing fix. A write that fills a fresh 1 GiB ext2 volume
(VBox, kernel+ext2 of main f3caf70166) panics: ASSERT DataStream.cpp:125 block != 0 in the page writer
(ext2_write_pages -> ext2_get_file_map -> Inode::FindBlock). Cause: Inode::_EnlargeDataStream() ignores the result of
DataStream/ExtentStream::Enlarge() and sets the full size even when allocation stopped at ENOSPC (_ShrinkDataStream
ignores Shrink() too). Haiku has the same code; Haiku ticket #16972 "Assert in ext2/DataStream.cpp" may be this.
ext2-short-growing-write (#1968) was tested on main + #905 (#905 does not touch WriteAt). Evidence: nvmm-audit/ext2-enospc/.

## Ports of air/OS kernel scaling fixes (USER 2026-12-23: port all three; CLAIMED by perf-scaling (4b00da))
Found while checking the forks for the open perf-audit findings; none is in RenkuOS or R5OS (searched PRs, main log,
R5OS PRs). Each becomes its own PR, author jmgasper, Ported-from/Ported-from-license MIT, as #1966. Order:
1. poll()/select() stop write-locking the descriptor table: airos-works/haiku ca687070e8 (#227), fd.cpp, vfs.cpp,
   vfs.h, +22/-6 (perf-audit F4). Branch port-select-readlock. SUBMITTED 2026-12-24 as #2013, MERGED 2026-12-25 (6ad8872a93; hf merged/port-select-readlock).
2. kernel mutexes spin while the holder runs, no direct hand-off: airos-works/haiku 72d400ef13 (#96), lock.cpp,
   lock.h, cpu.h, scheduler.cpp, thread.cpp, +491/-158 (perf-audit "root cause"; my exp-mutex-spin was never a PR).
   Branch port-mutex-spin. DRAFT PR #2055 (2026-12-24, rebased on main bac79fed01, 240b06fca6). Long soaks on both archs + laptop; spin-limit test queued on VBox.
3. VM scalable faults, page allocation and page daemon: airos-works/haiku c904deeeba (#97-#100), 16 files,
   +1643/-142. Overlaps my VM PRs (#1593 merged, #1756, #1779 merged 2026-12-24): merge carefully. Branch port-vm-scalable.
Tell perf-scaling before touching src/system/kernel/fs/fd.cpp, locks/lock.cpp or vm/ for these.

## Network PR review follow-ups (claimed 2026-12-24 by bfs-reset; replies posted on each PR)
(#1792, #1793, #1794, #1807 MERGED 2026-12-24; the follow-ups below can start.) From 12akakor's approvals of #1792/#1793/#1794/#1807/#1808 (all verified in the code). Descriptions updated; no pushes to the approved PRs.
- tunnel-uninit-delete-sem (after #1792 merges) — MERGED 2026-12-27 as #2047 (merged/tunnel-uninit-delete-sem).
- net-route-source-followup (after #1794 merges) — MERGED 2026-12-27 as #2048 (merged/net-route-source-followup); first-lookup gateway check left as a stated known limit.
- net-dup-address-followup (#1808 MERGED 2026-12-25; TAKEN OVER 2026-12-25 by pr-watch, not started): datalink_control() no notify_interface_changed() when add_interface_address() failed; DHCPv6Client treats B_FILE_EXISTS from AddAddress() as success (as SLAACClient).
- #1793 test on a non-tun driver: interface deletes during a download, emulated Ethernet NIC on a VM, then the laptop's own interface (needs a local re-add script: ssh runs over it). Results as a comment on #1793.

## nvmm-audit (alan-be): review follow-ups promised on GitHub 2026-12-24 (CLAIMED, user approved the replies)
Each starts after its PR merges, so the open PR keeps its approval. Queue: after bfs-repair-growing-files and the stress-ng 1 s item.
- #1953 follow-up, branch posix-lock-test-getlk-len: lockcases/getlkrd into src/tests/system/kernel as a POSIX lock test; F_GETLK reports l_len 0 for a lock to EOF that starts above 0 (normalize_flock() leaves OFF_MAX - start). 12akakor's note. #1953 MERGED 2026-12-24 (607c42c5), so this can start. 12akakor's hints (issuecomment-8038716490): in test_advisory_lock() test lock->end == OFF_MAX - 1, not the computed length (normalize_flock() stores OFF_MAX - start); test cases: open-ended lock starting above 0, the upper part after unlocking the middle of an open-ended lock, a read lock request against another team's read lock (F_UNLCK) and against a write lock (F_WRLCK).
- #1968 follow-up, branch ext2-resize-restore: restore the file cache and map inside Inode::Resize() when its WriteBack() fails (ext2_write_stat() returns directly today); bfsleak under src/tests (BFS + ext2). 12akakor's notes.
- #1817 follow-up, branch virtio-scsi-busy-abort: ExecuteRequest() Abort()s and still returns B_BUSY when queue_request_v() has too few descriptors, so scsi_io() requeues a finished request (panic "Unsent ccb was request to requeue"); return an error that doesn't requeue. Issue for the race in scsi_requeue_request(): OPENED 2026-12-24 as #1984. 12akakor's notes. 12akakor's hints (issuecomment-8041778202): only the case where Abort() already finished the request returns something other than B_BUSY; the B_BUSY from VirtioSCSIRequest::Start() (another request still running) stays, so scsi_io() requeues it. Test: a TEST ONLY build where queue_request_v() returns B_BUSY once under load (before: ccb finished and requeued; after: finished once with an error, I/O goes on). Mention in #1984 that other SIMs reporting a queue depth above one can hit the requeue issue too. Done 2026-12-24 (issuecomment-8042741490): virtio_scsi until #1817 merges, and Hyper-V (2 slots; B_BUSY only when both are taken, so only if both finish in the window). Needs 2 approvals (§4 path).

## kernel: a signal whose action is ignore (SIGCHLD by default) interrupts blocking syscalls with EINTR (found 2026-12-24, nvmm-audit)
CLAIMED 2026-12-24 by nvmm-audit (alan-be), branch signal-ignored-no-eintr (PR #2076 MERGED 2026-12-27; NARROWED 2026-12-24 on the user's "whatever is recommended" to the SA_RESTART restart of open(), ignored signals left to #1868; rebased dc856e36bb on main e2d39e62de; t393 queued on VM 110: alone + with #1868), after fifo-reader-no-early-hup. A child's exit
makes the parent's blocking open() of a FIFO fail with EINTR while SIGCHLD has its default action (proof:
nvmm-audit/stress-ng-early-exit/fifoeintr.c check 1). send_signal_to_thread_locked() interrupts any B_CAN_INTERRUPT wait
for a pending signal that is not blocked, and for SIGCHLD even when blocked; only syscalls that call
syscall_restart_handle_post() restart, so open() and others return EINTR. POSIX XSH 2.4.3 / errno EINTR: only for a
caught signal. Linux sig_ignored() drops it at send time; wait_for_child() here has its own condition variable. Haiku has
the same code. Signal core, §4: careful review of sigwait/sigsuspend/wait paths first.

### FAT: short-write undo can cut off a concurrent writer's data (UNCLAIMED)
Found by KevinAdams05 reviewing #1772 (2026-12-24). dosfs_write() copies without the node lock; if a write falls short while a second writer writes into the part the first write grew, _dosfs_undo_grow() truncates that part, the second writer's data with it. Needs a way to tell whether another write reached the grown part before undoing (e.g. a per-node write generation taken under the node lock); holding the node lock over the copy deadlocks with the page writer. Listed in #1772's Known limits. Not claimed by anyone yet.

### block_cache: bound the dirty-block walk in _GetUnusedBlock() (RELEASED by perf-scaling 2026-12-25: measured, not worth a change)
Under low resources every NewBlock() walks the unused list past all dirty (non-journal, e.g. FAT) blocks with the cache lock held; on 32-bit VM 109 a FAT churn run did 13-35 M skips and up to 14033 full walks that found nothing (details: abandoned/block-cache-unused-followup/STATUS.md). The skip was added by #1933 (mine). Timing runs queued (bf3-108 x86_64, ff3-109 32-bit). Fix will go into #2054 (branch block-cache-unused-followup) or its own branch block-cache-dirty-walk if it grows; nothing coded yet. 2026-12-25: timing done: 32-bit worst case 0.3 s cache-lock time per 24-min run (longest call 4.7 ms), x86_64 under 10 ms; not worth a change, claim released, nothing coded.
- Debugger TEAM_DELETED lost under strace -t -T: CLAIMED 2026-12-25 by nvmm-audit (alan-be), branch debugger-team-deleted-lost, PR #2130 READY 2026-12-25 (record: nvmm-audit/debugger-team-deleted-lost/STATUS). Checked: Haiku, air/OS, R5OS have the same zero-timeout write; no RenkuOS PR touches it: user_debug_team_deleted() (and thread_deleted) in src/system/kernel/debug/user_debugger.cpp write to the debugger port with a zero timeout; under strace -t -T the 10-slot port is often full, the message is dropped and strace waits forever. Stock 3596: 9/10 hangs with stress-ng --fifo 4 --pipe 4 -t 20 under strace -t -T (t398). Evidence: nvmm-audit/stress-ng-early-exit/STATUS. Haiku has the same code.
- 2026-12-25 nvmm-audit (alan-be) found, not claimed: bus_managers/scsi/device_scan.cpp:80 puts the LUN into the scan INQUIRY CDB for every device (same class as #2136, reserved bits for SCSI-3+ at LUN > 0 when the device is already registered). Separate follow-up; #2136 merged 2026-12-29 (921b02c0).
- 2026-12-25 nvmm-audit (alan-be) PR #2174 MERGED 2026-12-26 (511e7b2c8f, branch ahci-rw-length, air/OS 9287b70490 port, VM only by user choice): AHCI ahci_port.cpp:995 ASSERT(request->data_length == sectorCount * 512) panics a KDEBUG kernel on a raw READ(10) whose buffer is shorter than the transfer (t418, x86_64, stock 3596: AHCIPort::ScsiReadWrite < scsi_sync_io < periph_ioctl). Fix idea: fail with SCSI_DATA_RUN_ERR like the #2145 ata guard. Follow-up after #2145.

## Audit of the scheduler subsystems (user request, 2026-12-25)
DONE 2026-12-25 by nvmm-audit (alan-be) (result in sched-audit/STATUS). Was claimed 2026-12-25. CPU thread scheduler (kernel/scheduler) and I/O scheduler (device_manager
IOSchedulerSimple, IORequest, dma_resources). Follows the 2026-12-12 SMP/scheduler audit (smp-audit/README.md; its five
minor leftovers fold into this one). Plan and findings: sched-audit/STATUS.
- io-abort-request: CLOSED 2026-12-25 (draft #2178, user decision): duplicate of jasonkfirth's announced follow-up to #1906
  (jasonkfirth/Source pr/io-scheduler 6a12a7b113), which fixes the same bug more fully. Claim released. Lines below: history.
  IOSchedulerSimple::AbortRequest() is empty: a non-B_BUSY TranslateNext()/Prepare() failure retries the same request
  with fLock held, and TranslateNext() leaks its DMA buffer on every error return (permanent stall once they run out).
  Related: #1906 (jasonkfirth) fixes the leak, which would make it an endless spin; checked RenkuOS/air/OS/R5OS/Haiku:
  no fix. Needs fault injection to prove. Details: sched-audit/STATUS I1.

## SMP/debugger leftovers from the 2026-12-12 audit (unclaimed)
Investigated by reading on 2026-12-12 (smp-audit/README.md), split out of the 2026-12-25 scheduler audit as not scheduler code:
debug.cpp:875 sCPUsTrapped count; invoke_smp_msg() with haltCPU NULL; x2APIC ICR write barrier. None reproduced or fixed.

## Audit of the kernel slab allocator (user request, 2026-12-25)
CLAIMED 2026-12-25 by nvmm-audit (alan-be). Correctness audit of src/system/kernel/slab (object caches, depot, MemoryManager,
malloc front end). Plan and findings: slab-audit/STATUS. Performance/scaling of slab (TODO) stays separate.
Fixes CLAIMED 2026-12-25 by nvmm-audit (branches in my worktrees, drafts once code exists):
- F1 slab-maintenance-init (MERGED #2181, 09f63219, 2026-12-29): maintenance queue re-constructed after vm_init queued the page mapping caches (Slab.cpp).
- F2 slab-maintainer-flags (READY #2182): failed resize leaves cache flags set; low-memory handler deletes under sMaintenanceLock.
- F3 slab-area-commit (MERGED #2183, a6a425ae, 2026-12-29): _MapChunk/_FreeArea commit accounting (page count added to bytes, KDEBUG assert).
- F4 slab-hash-shrink-nowait (MERGED #2184, a59ce1e1, 2026-12-29): hashed cache table shrink waits for memory on the free path.
- F5 slab-lowmem-loop (MERGED #2223, 321a23f6, 2026-12-29, nvmm-audit): object_cache_low_memory() never ends when the cache it uses as end marker is deleted during the pass (= S1; e.g. a block cache at unmount). Haiku and air/OS have the same loop. S11 not included.
- F6 slab-lowmem-wakeup (MERGED #2224, fd164f6b, 2026-12-29, nvmm-audit): object_cache_low_memory() queues a cache whose reserve was asked for during the pass, but does not wake the maintainer. Haiku, air/OS, R5OS: same.
- F7 slab-resize-kernel-lock (READY #2233, kernel-slab-disk; 2026-12-29: new version d923ae34b9 pushed, tested on both VMs and the laptop, needs new approvals): deadlock between a thread that adds slabs to a cache and needs a new slab area (kernel address space lock) and a thread that holds that lock and waits for the first one in object_cache_reserve_internal() (= Q5). Haiku, air/OS, R5OS: same code.
- F8 memory-type-lock-alloc (nvmm-audit): x86 arch_vm.cpp allocates and frees with sMemoryTypeLock held, which can deadlock with a thread that has the kernel address space locked and sets a memory type. PR #2305 (96301950f3), ready for review since 2026-12-28; #2233 has to be merged first. t470 (x86_64), t471 (32-bit), t512 (laptop): forced deadlock on the kernel without it (VMs), none with it. t530 (x86_64) and t529 (32-bit): forced race for the arrays, 6 x 1800 rounds each, 0 failed. An earlier version of that test failed in 2 of 6 runs on 32-bit, because it waited for a thread that had already ended (mistake in the test). Left: approvals. Haiku and air/OS: same.
- Depot full/empty counts: user chose to port air/OS ea7797773e (perf-scaling, see "Port air/OS ea7797773e" below).

## Port air/OS ea7797773e: slab per-CPU depot stores + slab area bitmap (user decision 2026-12-25)
CLAIMED 2026-12-25 by perf-scaling (4b00da), branch slab-depot-percpu (port of airos-works/haiku ea7797773e,
jmgasper, 2026-12-24). Includes the depot full/empty count reset found by slab-audit. Touches slab/MemoryManager.cpp/.h
and ObjectDepot.cpp/.h. Stacks on / rebases onto nvmm-audit's slab-audit F1-F4 (they land first). Status:
slab-depot-percpu/STATUS. Draft PR #2180 (opened 2026-12-25).

## FAT: a new file reads back as zeros or another file's data (found 2026-12-25)
CLAIMED 2026-12-25 by perf-scaling (4b00da), branch fat-dirbuf-test (TEST ONLY so far). stress-ng dentry --verify next to
revio/hdd/fallocate at vm 60%: wrong 8 bytes in 3 to 5 of 8 parts, with and without #2056 (fat-extendfile-flush-deadlock/
STATUS). Suspect: vfs_bio.c gives each thread its own copy of a directory cluster and writes the whole copy back, so
neighboring entries go back to an old state. air/OS fixed that in 498fe31b93 (2026-12-25, only changed bytes written
back). 2026-12-26: more likely a signal during write(), which #1772 (merged 2026-12-28) handles (test gq-108.sh running; see STATUS). Related air/OS 2f0ac0b02c (sync()
hang): check whether RenkuOS 94730af46f already covers it. Files: fat/bsd/kern/vfs_bio.c, bsd/sys/buf.h,
kernel_interface.cpp (dev_bsd_node_uninit).

## bfs: checkfs misses shared blocks whose free is still pending (CLAIMED 2026-12-25, owner bfs-reset, branch bfs-check-pending-frees)
2026-12-26 07:20 OPENED as #2226 (v5, aa24de48d2). See submitted/bfs-check-pending-frees/STATUS. The text below is the history.
Regression of #1718 (merged), found by nvmm-audit by reading. Files A and B own the same blocks (damaged volume); A is deleted and
checkfs starts before the log is written: the blocks still look used when B is visited, so "missing" stays 0.
CORRECTED 2026-12-25: this is not known to lose data. stats.freed is uint64, so its "< 0" clamp never runs: the count becomes a
huge number, the repair condition is true, and B's blocks are written back as used. From the code, what is wrong is the report (huge
"could be freed" number, nothing missing). Only if as many other blocks are leaked would the count be exactly 0 and the repair skipped.
Do NOT make the clamp signed without this fix: that alone would skip the repair and leave B's blocks free.
Fix (local 3834bb06e7): write the log in StartBitmapPass() before the first inode. Test (shr.sh) on main and fix queued on VM 108 + 109,
not run yet; compare the checkfs output, not only "xl_b intact". Own PR.
RESULT VM 108 (x86_64) 2026-12-25 23:35, 3 trials each (merged/bfs-check-wrong-type-leak/evidence/vm108-r4-2026-12-25/shr-*.txt): on main the check right after the
delete says 0 not allocated and 18446744073709551488 could be freed, but repairs B: file intact after filling the volume, next check clean.
With the fix it says 128 not allocated, 0 could be freed; intact and clean too. So a wrong report only, no lost data. VM 109 still queued.
2026-12-25 23:45 renkuos-code-reviewer on 3834bb06e7: flush, locks and error paths fine; but deleting BOTH files that share blocks still gives the huge number (used_blocks is
reduced once per file). Fixed in v2 = 50c3b4b888 (local): count computed signed, 0 when negative; repair condition now "UsedBlocks() != usedBlocks or missing != 0", which decides
as main does today. NOT TESTED YET: shr.sh got a both-deleted case; in the queued VM 109 run, and a rerun (p, m) is queued on VM 108. The results above are for v1.
Also found, already on main, from reading only, NOT part of this fix and not reproduced: a deleted but still open file that is closed during the check is freed by the checking
thread (FileSystemVisitor holds the last reference -> bfs_remove_vnode()) after its blocks were marked; a repair then leaks them until the next repair. #2049 does not cover it: claimed below.
2026-12-26 00:10 v3 = 905bc5fcaa (local): v2 plus a syslog line with both counts when the number is negative, wording from the re-check (no blockers; the repair condition is equivalent to main's).
PASSED ON VM 108 (x86_64), merged/bfs-check-wrong-type-leak/evidence/vm108-freed-count-v3-2026-12-26: 3 trials each of one of two, both, and two of three sharing files deleted. main: 18446744073709551488 or
...551360 "could be freed" in all 9 trials, nothing missing. v3: 128 / 0 / 128 not allocated, 0 could be freed. Same repair in both: free blocks after it 15731, next check clean, files intact.
The syslog lines in shr-m.txt are from the v3 run before it (same times). VM 109 (32-bit) running since 00:08 with v3. NEXT: /code-review, ponytail, then the PR after VM 109 passes.
2026-12-26 00:15 v4 = a4328f7b58 (local, +11 -4) REPLACES v1-v3: the early log write is DROPPED. /code-review medium on v3, 1 important, confirmed by reading: the write clears the bits of
blocks a remaining file still uses, and a repair can allocate during the visit (VisitDirectoryEntry() -> SetName() -> attribute inode), so it could hand out one of them. v4 keeps only the
signed count, the syslog line and the repair condition. Ponytail (by hand): must none, should none, lean -0. Expected change against the v3 results: right after deleting one of two files, 0
not allocated (the blocks are missing only once the log is written); a repair still fixes them. v1-v3 results above do not count for v4: reruns queued on VM 108 + VM 109.
Open, already on main and REPRODUCED by nvmm-audit (tt341 case R; t436 with #2049 alone and with #2049 + #2090): blocks of a file that are marked free can be allocated during the check, before
the repair marks them used. In case R the output file of checkfs, on the same full volume, got 8 blocks of a file: its contents changed, next check "8 blocks already set". Known limit of #2049
and #2090, which only cover allocations after the repair. Not reproduced: the same through SetName() in the check itself. Any volume with missing blocks, not only shared ones. Possible fix:
no allocation by the checking thread until the bitmap is written back, or only from blocks known to be free. Not claimed.
2026-12-26 02:32 v4 PASSED ON VM 108 (x86_64), merged/bfs-check-wrong-type-leak/evidence/vm108-freed-count-v4-2026-12-26: 9 trials (3 cases x 3). main: huge number in all 9. v4: 0 not allocated / 0 could be freed, and "used_blocks is
N, but M blocks are in use" in the syslog. Repair as on main: 15731 free blocks after it, next check clean, remaining files intact. 
2026-12-26 03:56 v4 PASSED ON VM 109 (32-bit) as well, merged/bfs-check-wrong-type-leak/evidence/vm109-freed-count-v4-2026-12-26: same as on VM 108 in all 9 trials. Next: one more review of the final diff, then its PR.
2026-12-26 04:00 v5 (local aa24de48d2, +32 -5) replaces v4, which was reviewed again and is NOT to be sent: with the number set to 0, checkfs -c could print only zeros and succeed on a volume that needs a repair (/code-review). v5 adds the error
flag BFS_USED_BLOCKS_TOO_LOW, returned by BFS_IOCTL_STOP_CHECKING (size of check_control unchanged), and checkfs + bfs_shell print that the stored number of used blocks is/was too low. NOT TESTED yet: queued on VM 108 + 109 (jwt10.sh).
2026-12-26 05:57 v5 PASSED ON VM 108 (x86_64), merged/bfs-check-wrong-type-leak/evidence/vm108-freed-count-v5-2026-12-26: "too low" line printed exactly in the checks where the count is wrong, in all 9 trials; repairs as before. bfs_shell compiles with v5 and with #2073 r5, the symlink fix and
bfs-check-empty-log (no warnings), but its new line was not seen: BFS corrects used_blocks at mount. The 32-bit run deletes the files in bfs_shell itself. /code-review on v5: nothing. Build note: two zstd packages are gone from the server (404), copied from /system/packages.

## bfs: panic when a long symlink is created without memory for its file cache (CLAIMED 2026-12-26, owner bfs-reset, branch bfs-symlink-null-cache)
2026-12-26 OPENED as #2230 (v2, fc6c6153a4). See submitted/bfs-symlink-null-cache/STATUS. The text below is the history.
Seen by perf-scaling next to their FAT fix (fat-null-file-cache), confirmed by reading, not reproduced. bfs_create_symlink() gives a link with a long target (SHORT_SYMLINK_NAME_LENGTH and up) a file cache and a file map
and checks neither. When file_cache_create() returns NULL, WriteAt() -> file_cache_write(NULL) reads ref->disabled_count: kernel panic. Fix: B_NO_MEMORY when either is NULL, before
the write; the error path after it is the one a failed write already takes. The other callers are fine: Inode::Create() checks, and InitCheck() covers the Inode constructor.
Upstream Haiku, air/OS and R5OS (r5-operating-system/Source) have the same unchecked code, 2026-12-26. Fix written: 953794f0cb (local, +8 -3). NOT TESTED: forced-failure test on 64 and 32-bit is next.
RESULT VM 108 (x86_64) 2026-12-26 03:06 (merged/bfs-check-wrong-type-leak/evidence/vm108-r5-symlink-2026-12-26/slt-*), kernel with perf-scaling's TEST ONLY patch (fcinj.patch): main PANICS at the first
long symlink without a file cache (page fault at 0x2c in file_cache_write(), from bfs_create_symlink()). Fixed: "Out of memory", link absent, 400 forced failures, checkfs clean before and after a remount. VM 109 queued.
RESULT VM 109 (32-bit) 2026-12-26 04:38 (evidence/vm109-r5-symlink-2026-12-26/slt-*): same: main PANICS (page fault at 0x24 in file_cache_write(), from bfs_create_symlink()), fixed version passes. Left: reviews of the final commit, then its PR.
2026-12-26 04:45 v2 (local fc6c6153a4, +15 -3): /code-review found that a lookup with an ID from an old entry could reach the inode while it is published without a file cache, and bfs_read_link() would panic. Found by reading, not reproduced; bfs_read_link()
now fails there. Symlink tests repeated on VM 108 + 109 (queued, jwt11.sh); code-reviewer on v1: none; /code-review on v2: nothing in the change.
RESULT v2 VM 108 (x86_64) 2026-12-26 06:06, merged/bfs-check-wrong-type-leak/evidence/vm108-symlink-v2-2026-12-26: passed, same as v1. VM 109 queued, then its PR.

## bfs: a checkfs repair frees blocks the log still has old copies of (CLAIMED 2026-12-26, owner bfs-reset, branch bfs-check-empty-log)
The bitmap repair does not go through BlockAllocator::Free(), so blocks it frees are not kept from file data until the log has no old copy of them (#1718). REPRODUCED on x86_64, main + the 5-line #2073 r5: remove 24
wrong-type files with checkfs, run checkfs again (frees their blocks), fill the volume, fsync, copy the image (power cut), replay: 4 of 6 trials with 3 changed fsynced files (cr2-r5.txt). On 32-bit: 5 of 6. Damaged volumes only.
Fix (local 147dcfab91, +48 -6): _EmptyLog() before the bitmap is written, only when there is something to repair, and stop when the log cannot be written. Two small text conflicts with #2049 + #2090 (keep both sides).
Tests queued on VM 108 + 109 (jwt9.sh). Cost: one more write-back of the log and all changed blocks per check that repairs something.
RESULT VM 109 (32-bit) 2026-12-26 05:39, merged/bfs-check-wrong-type-leak/evidence/vm109-empty-log-2026-12-26, fix + #2073 r5 (er) against r5 alone, same kernel: cr2.sh 0 of 6 trials with changed files with the fix, 2 of 6 without (5 of 6 in the run at 04:19, so the failure rate varies);
cr.sh 0 of 6; shr.sh and rt.sh as on main, checks clean. 6 trials are few: use at least 20 per variant in the retest after the rebase.
RESULT VM 108 (x86_64) 2026-12-26 05:41, merged/bfs-check-wrong-type-leak/evidence/vm108-empty-log-2026-12-26: cr2.sh 0 of 6 with the fix, 4 of 6 without; the rest as on VM 109. Over all runs: 0 of 12 with it, 15 of 24 without.
Rebase after #2049 + #2090 (agreed with alan-a1): call _EmptyLog() after _ApplyChangedRuns() and the count, before SuperBlock().used_blocks is set and before _WriteCheckBitmap(), so that an early return changes nothing.
2026-12-26 05:25 #2049 (a4dddacb60) and #2090 (c9d6055560) are pushed. Merge check: #2073 r5 and bfs-symlink-null-cache clean; bfs-check-pending-frees v5 trivial (both add a CheckVisitor member, keep both); bfs-check-empty-log needs its rebase.
Now 416941ee21 (commit message corrected, same code). Review 2026-12-26 (code-reviewer): no blockers; locking, stale count and error returns checked. Its one correction: a failed first log write undoes nothing on main, the message said it can.
Noted, already on main, not in this fix: _FlushLog() overwrites a failed log write's status with FlushDevice()'s (affects Sync(), MoveLog(), Grow()); a possible deadlock when an image file mounted from the volume grows during the flush (not confirmed).
Not in Haiku, air/OS or R5OS, no RenkuOS PR has it. See the next lines for the other reviews. VM 108 run waits for perf-scaling (booked 03:07, about 3 h).
2026-12-26 /code-review (high): nothing in the change. It reported main's removed-inodes list bug on its own, with the same fix as #2073 r5. Ponytail: Bugs/Risk none; Slow: one write-back per repair; Lean: the retry
loop is much like the one in Volume::Grow() (Volume.cpp:960), kept separate so that this fix does not touch Grow(). Left before its PR: VM tests on 108 + 109, rebase after #2049 + #2090.

## bfs: checkfs repair leaks a deleted file that is closed during the check (PR #2279, #2073 merged 2026-12-29: rebased, VM tests on current main passed, laptop run queued, owner bfs-reset)
Already on main; found by review from reading only, not reproduced. A file is deleted but still open when checkfs starts, and is closed during the check. FileSystemVisitor then
holds the last reference, so bfs_remove_vnode() runs in the checking thread (which owns the journal and allocator locks) and frees blocks already marked in the check bitmap.
Effect: a check-only run counts wrong; a repair writes the blocks back as used, so they leak until the next repair. No lost data. #2049 does not cover it (tracks allocations only).
Careful: a freed run can also belong to another visited file on a damaged volume, so its bits cannot simply be cleared. Idea: keep the reference until the check ends.
First step: reproduce it (close the file while checkfs visits a large volume).
Fix written 2026-12-26 (local 965b61744d, +12 -1 in FileSystemVisitor.cpp): the check keeps its references to deleted nodes until it has ended. Test crm.sh closes the nodes right after the check has started; runs queued on VM 108 + 109 (main against the fix).
Not in Haiku, air/OS or R5OS (same code there), no RenkuOS PR has it. #2049, #2090, #2226 and #2073 merge cleanly with it. It must merge after #2073.

## bfs: checkfs may treat a removed index that a query still holds as a directory (PR #2280, owner bfs-reset)
From reading only, not reproduced yet. rmindex (root only) while a query is open on the index leaves it in the list of removed inodes. FileSystemVisitor walks it like a directory; its entries are live files of the wrong type for an index.
Result of the trace 2026-12-26: live files are NOT removed (BPlusTree::Find() refuses index trees). A check reports false errors; a repair renames the inodes to their index key until it gets to the real directories, leaves INODE_DONT_FREE_SPACE set
(blocks of files deleted later leak), and may skip the bitmap repair. Fix 2faec11f1a (local, one condition in FileSystemVisitor::Next()), test rmi.sh queued on VM 108 + 109 with the closed-file fix.

## bfs: a second checkfs skips the bitmap repair after a failed bitmap write (CLAIM DROPPED 2026-12-26 by bfs-reset: #2090 fixes it)
Already on main; found by review from reading only, not reproduced. A repair sets SuperBlock().used_blocks before it writes the bitmap. If that write fails and no block is missing, a second checkfs on the same mount sees
matching counts and does not repair the bitmap. Related: #2049, #2090, #2226 (same function; whichever merges later is rebased).
Result 2026-12-26 (by reading, not run): real on main, but #2090 (c9d6055560) already covers it: BlockAllocator::RebuildGroups() counts used_blocks anew from the bitmap after the write, also when that failed. No separate PR.
A small fix for main alone (+5 -3, set used_blocks after the write loop) and a test script are kept locally, only for the case that #2090 is not merged.

## Hash tables resized with a waiting malloc() under a lock: siblings of the vnode table (#2232, merged 2026-12-28)
Block cache tables: see block-cache-hash-no-wait/STATUS.md. Swap hash table (VMAnonymousCache.cpp): checked 2026-12-29 by reading, no change needed. swap_hash_resizer() allocates without sSwapHashLock and only
swaps the tables under it, and all swap block allocations under the lock use CACHE_DONT_WAIT_FOR_MEMORY.

## FAT: panic when a file's cache can't be created under low memory (found 2026-12-26, owner perf-scaling, branch fat-null-file-cache)
VM 108 (x86_64), main bac79fed01 + #2056 r2, stress-ng vm 85% + revio/hdd/dentry on FAT:
`ASSERT FAILED fat/support.cpp:1374: bsdNode->v_type == VDIR`, low resource manager in free_vnode() -> _dosfs_fsync() ->
sync_clusters(). file_cache_create() returns NULL without memory; _dosfs_read_vnode() and dosfs_create() don't check it, and
_dosfs_fsync() takes a NULL cache to mean "directory". dosfs_create() also ignores the status of publish_vnode().
Same code on main, Haiku, air/OS and R5OS; no PR for it. Not #2056 code (that one is about vn_fsync_buf()).
Siblings that also store the result unchecked: btrfs, exfat, nfs4, iso9660, bfs_create_symlink() and the bfs Inode constructor
(bfs: only bfs_create_symlink, bfs-reset has it). iso9660, exfat, nfs4 and btrfs: perf-scaling, after the FAT change.

## ATA subsystem: full audit (user request, 2026-12-26)
CLAIMED 2026-12-26 by nvmm-audit (alan-be), STARTED 2026-12-26: findings in ata-audit/STATUS, fixes being drafted (branches ata-*, atapi-byte-count, local).
Scope, in this order:
1. bus_managers/ata (91 KB): every IDE and legacy SATA disk goes through it. First in the "little churn" table below.
2. generic/ata_adapter (28 KB) and the busses/ata drivers: generic_ide_pci, legacy_sata, silicon_image_3112,
   promise_tx2, highpoint_ide_pci, it8211, ide_isa.
3. busses/scsi/ahci (110 KB): the ATA command side of modern SATA.
4. The edges only: how requests come from bus_managers/scsi, scsi_disk and scsi_cd (ATAPI).
Look for: timeouts, resets and late interrupts (use after free, two requests at once), error and sense mapping,
sector counts and LBA28/LBA48 limits, scatter/gather and DMA boundaries, PIO/DMA fallback, short ATAPI transfers,
IDENTIFY data from a bad device, cache flush and write errors that get lost, removal, locks, both archs.
Compare with Linux libata, FreeBSD ata/ahci and upstream Haiku.
Known already, don't redo: #2145 (requests without data; scsi, ata), #2174 (ahci length check), and the AHCI timeout
item in IN-PROGRESS.md (nvmm-audit). Check open PRs again at the start.
Tests: VM 110 boots from IDE, VM 109 uses AHCI; QEMU can inject disk errors (blkdebug). Laptop last, if at all.
Method: all four review tools. Security bugs go to private reports, not here.


## BFS: the low resource manager waits for the journal lock under low memory (found 2026-12-26, CLAIMED by perf-scaling (4b00da), branch bfs-put-vnode-journal-wait)
Laptop (8 CPUs, 32 GB) froze for good under stress-ng vm (all but 80 MB) + hdd/dentry on BFS + ls -l of 24,000 files, main c639abb951
+ vnode-table-no-wait + #2183, KDL (photos, kept locally): a growing write holds the journal lock ("bfs journal") in Inode::WriteAt() ->
file_cache_write() -> reserve_pages() (475 pages free, 512 not to be touched, 0 modified). The low resource manager waits for that lock:
free_unused_vnodes() -> bfs_put_vnode() -> Transaction::Start() for TrimPreallocation(). Nobody frees memory any more, the OOM killer
does not start either. Not from the two changes in that kernel: neither touches this code.
Idea: bfs_put_vnode() only tries the journal lock and leaves the preallocated blocks for the next time, as it does while checkfs runs.
Before writing it: check air/OS, R5OS and Haiku; repro on a VM first.

## Disk I/O fails with "Out of memory" under low memory (found 2026-12-26, CLAIMED by perf-scaling (4b00da), branch wired-range-low-memory)
Laptop syslog, low memory run of 07:09: "nvme_disk: failed to lock memory: Out of memory", then "could not read block ...: I/O error",
"could not read inode", and ls prints "General system error". lock_memory_etc() allocates its VMAreaWiredRange for a kernel buffer with
HEAP_DONT_WAIT_FOR_MEMORY at normal priority; with few free pages that fails, and with it the whole read or write. Same code for every
disk driver (IOSchedulerSimple, nvme, IOCache, scsi), so block cache and BFS log writes can fail this way too. Not in this run: seen for
reads only. Same code in Haiku, air/OS and R5OS; no PR found. Idea: VIP priority for that allocation, maybe a reserve. To check: what a
failed log write does to the volume. Separate, small: BPlusTree::_SeekDown() returns B_ERROR for any failed block read.

## File systems: file_cache_create() result not checked (iso9660, nfs4; ntfs frees a published node) (claimed 2026-12-26 by perf-scaling, started, branch fs-null-file-cache)
One commit per file system; exfat waits for #1309. Written, tests next. Details: fs-null-file-cache/STATUS.md.

## block_cache: resize the hash tables without waiting for memory (claimed 2026-12-26 by perf-scaling, started, branch block-cache-hash-no-wait)
The low resource manager waits for memory under cache->lock when it shrinks the block hash table. Uses the allocator idea of #2232; goes after
#2183 (both merged). Draft PR #2427, tested on both architectures on an older base. Details: block-cache-hash-no-wait/STATUS.md.

## VM: old data instead of zeros after fork(), shrink and regrow of an area; calloc() can be affected (owner nvmm-audit, branch vm-regrow-after-fork)
CLAIMED 2026-12-26 by nvmm-audit (alan-be), REPRODUCED 2026-12-26 on x86_64 (t463, main): 16384 of 16384 regrown bytes not 0, 16 of 16 calloc() blocks
not empty (with malloc's cache of large blocks turned off). After fork() a writable area gets a new cache on top of the shared one.
Shrinking only cuts the new cache; growing again shows the old pages of the shared one while the other team lives. malloc's PagesAllocator takes grown
memory as cleared. Old data of the same program only. Haiku and air/OS: same code; no PR found. Second draft hides the old pages
instead of refusing to grow (refusing would make sbrk() fail); reviewed, builds next (VM runs queued), no PR yet. Test: regrow_after_fork_test.c.
Public issue: #2007 by KevinAdams05 (2026-12-24), same cause, seen on x86_64, x86_gcc2h and arm64, in the child and in the parent. The PR will say "Fixes #2007".

## devfs: port Haiku's permission checks for device nodes (owner nvmm-audit, branch devfs-permissions)
CLAIMED 2026-12-26 by nvmm-audit (alan-be), user OK. Haiku 92a19ad7bf + fa3c1f61f4 + e15fd48f3b. The weekly import left the first two out (public issue
#1771): they depend on dc9fe551ff, which has a bug of its own, and 0644 locked non-root programs out of /dev/null, which e15fd48f3b fixes. Only the
permission part is ported, without dc9fe551ff. Draft PR #2260 (b024614bb2). 2026-12-26 t474 (x86_64):
permission test fails on the nightly, passes with the port (188, and 203 checks with a USB disk plugged in), terminal and USB replug stress 0 failed, 0 panics.
t475: mkfs as another user wipes a USB disk on the nightly, is refused with the port; ssh login as another user works, disks refused.
t468 (32-bit x86_gcc2h): same results, 143 and 158 checks pass, 0 panics.
Left: real hardware.
  2026-12-27 t501/t502 (x86_64, desktop): DriveSetup, Terminal, su and a CD work; disks refused to other users.
  2026-12-27 t515 (laptop i7-7700HQ, NVMe + USB hard disk, port only): all checks pass, mkfs/mount of the USB disk refused to other users, ssh logins and 16 users with
  145000 terminal rounds each fine, 0 panics, stock restored.
  2026-12-28: four commits for terminals added (owner set when the master is opened, checked again under the lock; master busy while an old slave is open; /dev/tty only for
  its session), pushed as 5bd50194eb. Review of the code: no open findings. t531 (x86_64): the new checks fail without them and pass with them, all earlier tests pass, 0 panics.
  2026-12-28 t535 (laptop, built from 5bd50194eb): all checks pass, interactive shell and su fine, 30553 race rounds and 16 users with 119000 terminal rounds each, 0 failed,
  0 panics, stock restored. USB disk not connected in this run.
  2026-12-28 t532 (32-bit x86_gcc2h): 143 and 158 checks pass, 20942 race rounds with 0 failures (8893 of 8976 without the second check), USB replug 5 of 5, 0 panics.
  Marked ready for review 2026-12-28.

## block_cache prefetch: a block can be recycled into the same prefetch (claimed 2026-12-26 by perf-scaling, starting now, branch block-cache-prefetch-busy)
BlockPrefetcher::Allocate() puts each new block on the unused list before it is marked busy. When memory is low, the next NewBlock() can take it back, so two disk
blocks share one buffer; if the read fails, the block is removed and freed twice. Only FAT prefetches. Shown with a test kernel, draft #2287. Haiku has the same code.


## ext2: rmdir deletes a directory that still has files in it (PR #2394, ready, owner bfs-reset, branch ext2-directory-removal)
REPRODUCED 2026-12-26 on stock 4281 (x86_64 guest, images from mke2fs, ext2 and ext4): rmdir and rename over a directory with files succeed, the files are gone; 36 of 44 results wrong, all controls right.
ext2_remove_dir() never checks that the directory is empty, and ext2_rename() doesn't check it either before it replaces an existing directory. Haiku, air/OS and R5OS have no check either.
Same branch: ext2_rename() moves a file into a removed directory; Inode::Create() has the check (get_vnode_removed()).
First two fixes passed on VM 108 (68 of 68, main 16 of 68). renkuos-code-reviewer then found more ways to the same loss: unlink() and remove() of a full directory, rmdir() on a file (frees its directory), link counts after a replaced directory, errors ignored in ext2_rename(), old ".." in the entry cache. All fixed in one series of 8 commits (691f7079306), DRAFT PR #2394 since 2026-12-29. Tested on VM 108 and 109, see submitted/ext2-directory-removal; the laptop run is open.

## ext2: a new file can get the contents of an old directory block (CLAIMED 2026-12-26, owner bfs-reset, branch ext2-discard-blocks)
Now draft PR #2402 (2026-12-29), see submitted/ext2-discard-blocks/STATUS. The text below is from the first version.
Found by the test of ext2-directory-removal on VM 109: on ext4 images, the last small file written after a directory with 1500 files was removed had 00 00 00 00 f4 0f.. (an empty directory block) after the remount, in 2 of 2 images; e2fsck is clean.
Cause (by reading): ext2 never calls block_cache_discard(), so dirty blocks of a removed directory are written later, over the new data. BFS and FAT call it. Haiku, air/OS and R5OS have the same code.
Fix: discard in Volume::AllocateBlocks() (local). Test on main and with the fix queued on VMs 108 and 109.

## ext2: first use of an uninitialized ext4 block group marks its metadata free (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-abort-counts-block-groups)
PR #2396, ready, 1 of 2 approvals 2026-12-29, waits for #2375 and the ext2 series (submitted/ext2-abort-counts-block-groups).
REPRODUCED 2026-12-27 on stock 4281 (x86_64 guest): on images without flex_bg, groups 4 and 6 have 8192 blocks counted free, 7678 in the descriptor ("_InitGroup(): Mismatch"). AllocationBlockGroup::_InitGroup() marks the reserved blocks and then unmarks the whole group, and Allocate() ignores its error, so files can be written over the bitmaps and the inode table. Damage to files not shown yet. The mke2fs default (flex_bg) has no metadata in these groups. Haiku, air/OS and R5OS have the same lines; no RenkuOS PR or issue.
DAMAGE SHOWN 2026-12-27 on main (VM 108 and 109): 798 of 800 files right after a remount, e2fsck finds blocks used by two files; fixed: 800 of 800, clean. Fix 8b6070ddab (local). Side result: on 4281 a full ext4 volume panics the kernel ("sparse write attempt"); fixed on main by a5d5642a6c (tested: "No space left on device", no panic). ext2-discard-blocks may have to wait for this fix, since block_cache_discard() can panic when such a block is allocated.

## block_cache: a failed write in block_cache_discard() panics (CLAIMED 2026-12-27, owner bfs-reset, branch block-cache-discard-write-error)
By reading, NOT reproduced yet: block_cache_discard() ignores the error of its write, then ASSERTs that the block has no previous transaction. BFS calls it for every allocation, and ext2 will with ext2-discard-blocks, which waits for this. Same code in Haiku, air/OS and R5OS; no RenkuOS PR or issue. No overlap with #2054 and #2287 (other functions).
Now part of PR #2401 (ready): the function returns an error, and the file system aborts the transaction. See submitted/block-cache-discard/STATUS.

## block_cache: wrong block counts after cache_detach_sub_transaction() (CLAIMED 2026-12-29, owner bfs-reset, branch block-cache-discard-v2)
By reading, NOT reproduced yet: a block that is discarded and used again in the sub transaction is counted for both transactions, so the old one is never reported as written and its log space is not freed. Blocks that were empty before the transaction get lost for the new transaction, or fail an ASSERT().
Existing fixes: air/OS 636cf4a760 (2026-12-24) corrects the counts as part of a larger change that makes starting a sub transaction faster. Haiku has the old code; R5OS was not checked, its file was not found at the usual path. No RenkuOS PR or issue found.
A small fix with new block_cache_test cases exists locally. Decided by the user 2026-12-29: the small fix now, with credit to air/OS; its faster sub transactions as a separate PR later. REPRODUCED 2026-12-29 on VM 108 with block_cache_test and the old code: the old transaction has 0 blocks instead of 1 after a block was changed and discarded in the sub transaction. The fix passes there. DRAFT PR #2401, see submitted/block-cache-discard/STATUS.

## ext2: the checksum of the journal super block is not updated (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-journal-sb-checksum)
Found 2026-12-27: on an ext4 volume with metadata checksums (journal checksum version 3, set by Linux), the checksum of the journal super block is wrong as soon as the volume is mounted for writing, so after a crash or power cut e2fsck says "Journal superblock is corrupt". After a clean unmount it is wrong too, once the log was written a few times. Same code in Haiku, air/OS and R5. No PR or issue found. Two-line fix, tests passed on VMs 108 and 109. DRAFT PR #2354, reviews still open. Split off from "journal recovery replays nothing that RenkuOS wrote" below.

## ext2: free counts are wrong after a failed transaction (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-abort-counts-block-groups)
PR #2396 (ready), same branch as the uninitialized block groups.
BOTH fixes are one branch since 2026-12-28 (two commits), as they change the same code. In review; tests with a failed log write and with small block groups are queued.
REPRODUCED 2026-12-27 on main (VMs 108 and 109): after a write that failed with "No space left on device", the super block has a negative number of free blocks, and the volume can only be mounted read-only. Volume::TransactionDone() would reload it, but nothing calls it; group descriptors are not restored at all. Fix tested on VMs 108 and 109 (18 of 18 right, main 6 of 18 wrong; e2fsck: 12 of 12 images clean, main 0 of 12). Reviews next, then the draft PR.

## ext2: the checksum of the extents in the inode overwrites its generation (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-inline-extent-checksum)
REPRODUCED 2026-12-27 (VM 108): SetExtentChecksum() also writes a checksum after the extents in the inode, where i_generation is. The root directory's generation changed from 0 in all metadata_csum images, and e2fsck reports "directory passes checks but fails checksum" for 5 blocks in one of them. metadata_csum is the default of mke2fs. Haiku, air/OS and R5OS have the same code; no RenkuOS PR or issue. Also REPRODUCED 2026-12-27 on stock: a file of 300 extents could not be read at all after a remount ("Bad data"). PR #2334.

## block_cache_sync() returns B_OK while blocks are still being written (noted 2026-12-29, bfs-reset, nobody works on it)
BY READING, fits a laptop log: block_cache_sync() skips blocks for which CanBeWritten() is false, also those that the block writer is writing right now (busy_writing), and does not wait for them. If that write then fails, the sync has already returned B_OK. Seen when a real USB stick with ext4 was pulled during the write back (2 of 5 rounds, submitted/ext2-sync-journal/laptop-usb-pulled-fixed.txt): the block cache logged "could not write back", but the sync of the unmount reported no error. All file systems with a block cache are concerned. Possible fix: wait for the busy blocks before returning, and return their error. Not checked yet: other systems, open PRs.

## unmount can hang after a USB disk was pulled (noted 2026-12-29, bfs-reset, nobody works on it)
SEEN 2026-12-29 with an emulated USB disk (ext4, VMs 108 and 109): unmount does not return within 90 s. On stock 4281 and with #2375 in the round with nothing to write (2 of 14 rounds each), with the fs_unmount() test change in 4 of 14. The syslog of all these rounds has "usb_disk: sending the command block wrapper failed: Operation canceled" and control pipe timeouts, but some rounds that did not hang have them, too. CAUSE NOT KNOWN: no stack traces were taken. Next step: repeat it and get the stack traces of unmount and the USB explore thread. Not tried with BFS.

## ext2: changes of extent index blocks can be lost (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-extent-index-writable)
PR #2335.
REPRODUCED 2026-12-27 (panic in Enlarge() on stock 4281 and on main, VM 109; fixed version passes): ExtentStream::Enlarge() opens an index block read-only and then adds an entry to it, so the change is not in the transaction. With a tree of 2 or more levels it also writes path[-1] when the root in the inode still has room. Needs a very fragmented file (337 extents or more with 1 KB blocks). Haiku, air/OS and R5OS have the same code; no RenkuOS PR or issue. Fix 4c7f1b2331, results in submitted/ext2-evidence-2026-12-27.

## ext2: extents of 32768 blocks are stored with length 0 (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-extent-length)
REPRODUCED 2026-12-27 on stock 4281 (file resized to 400 MB, then written: "PANIC: sparse write attempt"): ext2_extent_entry::SetLength() masks the length with 0x7fff, but Enlarge() creates extents of up to 0x8000 blocks. With 4 KB blocks, 128 MB of a large file then look like a hole. A 400 MB file written 1 MB at a time was fine. Haiku, air/OS and R5OS have the same code; no RenkuOS PR or issue. Fix and test written.

## ext2: journal recovery replays nothing that RenkuOS wrote (CLAIMED 2026-12-27, owner bfs-reset, no branch yet)
BY READING, not reproduced yet: the commit block gets the sequence number after the one of its descriptor block, so the scan stops before the first commit. Linux and e2fsck would stop there as well. SHOWN on stock 2026-12-27: with checksums in the journal (which Linux turns on when it mounts a metadata_csum volume), the journal superblock is "corrupt" for e2fsck after five transactions and a NORMAL unmount, and in copies of the mounted volume; e2fsck can repair it; fChecksumEnabled is never true, so the checksum is not updated. Also: _CountTags() uses a wrong tag size, and with several descriptor blocks the first commit block is written over the second descriptor.

## vfs: a forced unmount gives up when the sync at its start fails (CLAIMED 2026-12-27, owner bfs-reset, branch vfs-force-unmount-sync-error)
REPRODUCED 2026-12-29 with an emulated USB disk that is pulled (ext4, VMs 108 and 109, submitted/ext2-sync-journal/vm10?-usb-pulled-*.txt): the volume stays mounted for good, later unmounts fail with "General system error", 4 of 14 rounds on stock 4281, 9 of 14 with #2375 (stock panicked in 8). Also with a real USB stick on the laptop (2 of 5 rounds, build with #2375, 2026-12-29). With the one-line change below as a test: 0 of 14. Still parked, see below.
By reading: fs_unmount() returns the error of fs_sync() before it looks at B_FORCE_UNMOUNT, so a volume on a removed device stays mounted. Named as "not in this PR" in #1916 (DruSatori), seen in its stress runs; air/OS already has the fix (airos-works/haiku#222). ext2 hides the error today; ext2-sync-journal would return it, so that branch waits for this one. Needs a test with a USB disk that is pulled (VM 110 or 108), with #1916, #1892 and #1855 in mind.
PARKED 2026-12-27 after a code review (all by reading): the one-line change alone isn't safe. (1) fs_sync() also fails with B_BUSY while the volume is being unmounted; a second forced unmount would then keep a root vnode reference and wait for sMountOpLock, while the first one waits for that reference. (2) KPartition::RemoveChild() holds the disk device manager lock while it unmounts, against the lock order of fs_mount(); #1916 changes this. (3) FAT marks the volume clean, though writes failed. (4) BFS and ext2 delete the journal before block_cache_delete() can write its last blocks. Do it after #1916, and only ignore errors of the sync itself. ext2-sync-journal no longer waits for this: it returns only the first of several failures.

## ext2: writing into a hole of a sparse file panics (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-write-hole)
REPRODUCED 2026-12-27 on stock 4281 (laptop guest): 7 bytes written into a hole of an ext4 file made with e2fsprogs, then sync: "PANIC: sparse write attempt" (vfs.cpp, common_file_io_vec_pages(), from ext2_write_pages()). ext2 cannot fill holes. main has the same code; Haiku, air/OS and R5OS have no check either; no RenkuOS PR or issue found. Plan: refuse such writes with an error. Filling holes would be a separate feature.

## ext2: the count of unused inodes is never updated for an empty block group (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-unused-inodes)
FOUND 2026-12-27 with e2fsck on images of a test with 4100 inodes (VM 108, main + my ext2 fixes; the code is the same on main, Haiku, air/OS and R5OS): in InodeAllocator::_AllocateInGroup() "InodesPerGroup() - UnusedInodes() - 1" underflows if all inodes of the group are unused, so the count stays. e2fsck reports the files of such groups as "in the unused inodes area"; e2fsck -p corrects it, no file was lost. By reading Linux code from memory, not tested: if Linux has not finished its lazy initialization of the inode tables, it could zero inodes that are in use. Also: _InitGroup() doesn't set the padding bits of the inode bitmap, and its errors are ignored.

## ext2: removing or shortening an extent file with a hole never ends (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-shrink-holes)
REPRODUCED 2026-12-27 on stock 4281 (ext4 file with a hole, made with e2fsprogs: truncate() did not end within 30 s, rm not within 40 s, and creating another file on the volume was blocked): ExtentStream::Shrink() counts down by the lengths of the extents only. With a hole, no entries are left while blocks still seem to be there, and the loop never ends, with the transaction open. Also for files with an extent of length 0 (see ext2-extent-length). Enlarge() also joins a new extent with the last one if only the physical blocks are adjacent, though there can be a hole between them. Needs ext2-write-hole and ext2-extent-length first. Not covered: appending to a file with blocks preallocated past its end can add an overlapping extent (by reading, older bug).

## ext2: the last block group is not freed if a range ends at its end (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-free-last-group)
BY READING (code review): BlockAllocator::Free() frees "(end + 1) % blocks per group" blocks of the last group, 0 if the range ends with the group. The blocks stay marked as used, and the counts no longer match, so the volume is read-only at the next mount.

## ext2: appended data goes to the wrong place after a truncate inside a block (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-file-map-offset)
Port of airos-works/haiku f93b28676f (jmgasper, 2026-12-25): ext2_get_file_map() ignores the offset inside a block. main has the bug; Haiku and R5OS have the same code. Test on stock (scripts/e2map.sh) is running. ext2-write-hole needs it first.

## ext2: data appended after a hole lands in the hole (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-extent-join)
ExtentStream::Enlarge() joins extents that are only adjacent on the disk, not in the file. Split from ext2-shrink-holes, as ext2-write-hole needs it. Haiku and air/OS have the same code. Order: ext2-file-map-offset, ext2-extent-join, ext2-write-hole, then ext2-shrink-holes (also needs #2337).

## ext4: data after a hole at the end of an extent block reads as zeros (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-hole-length)
ExtentStream::FindBlock() takes a hole after the last extent of a leaf as the rest of the file. Only for files with more extents than fit into one block (340 with 4 KB) and holes, as Linux makes them. Haiku, air/OS and R5OS have the same code. ext2-write-hole needs it first.

## ext4: wrong checksum of a directory block after its last entry was removed (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-remove-entry-checksum)
FOUND 2026-12-27 with e2fsck on images of a test (VM 108, main + my ext2 fixes, 64-bit): 1500 files created in an ext4 directory and all removed: "directory passes checks but fails checksum" for 16 blocks. DirectoryIterator::RemoveEntry() returns before SetDirEntryChecksum() if the entry was the only one in its block. Same code on main, Haiku, air/OS and R5OS; no open PR.

## ext2: names with equal hashes in large directories (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-equal-hashes)
REPRODUCED 2026-12-27 on stock 4281 (evidence: submitted/ext2-evidence-2026-12-27/stock-equal-hashes.txt): a new file was gone after its block was split, and a file from Linux was listed, but could not be opened. When a full directory block is split, DirectoryIterator::_SplitIndexedBlock() keeps names with the same hash as the last one in the first block, but copies them after the last entry's length and the checksum were set, so they should not be found any more. Also, names with equal hashes that continue in the next block are not followed: HTreeEntryIterator never reads the mark in the entry of the root node. Haiku, air/OS and R5OS have the same code; no issue or PR in RenkuOS. Fix written (c46c7e789ca), runs on VMs 108 and 109 are queued.

## A mounted disk image is unmounted by force when memory runs short (found 2026-12-27, CLAIMED by perf-scaling (4b00da), branch image-media-check-low-memory, PR #2351, ready for review since 2026-12-29)
KFileDiskDevice::GetMediaStatus() calls stat() on the image's path every second and takes every error for "media removed". The media checker then unmounts the volume by
force, also while files are written. When memory is out, the lookup of the path can fail; bfs_lookup() returns B_ENTRY_NOT_FOUND for any failure to load the inode, so
checking the error code is not enough. Seen twice in low memory tests (once on main without other fixes): fs_unmount() waits for the open files, then "Media removed from
/dev/disk/virtual/files/4/raw", and all 8,000 files are gone from the mount point. Proven 2026-12-27 (3 of 14 low memory rounds unmounted without the fix, 0 with it): image-media-check-low-memory/STATUS.md.
Haiku has the same code. Not the media checker panic (bfs-reset, 2026-12-22), and #1916 changes other functions.
Checked 2026-12-27 (forks only after the first draft of the fix): no fix in Haiku, air/OS (master 2026-12-27, same function), R5OS (its #6180 says the check every second is unchanged),
or RenkuOS PRs and issues (pr-watch searched too). A dry run on stock 4281 also shows: renaming a mounted image unmounts it by force; a new image with the name of a deleted
one can't be mounted (R5OS #6180 fixes that, not part of this).

## ext2: changes made after a sync are lost at unmount, or panic it (PR #2375, READY 2026-12-29, claimed 2026-12-27, owner bfs-reset, branch ext2-sync-journal)
Volume::Sync() calls Journal::Uninit(), which also marks the log as not started. Until the next transaction is written, another sync or the unmount writes nothing: the last changes are lost, or block_cache_delete() panics. Both reproduced on stock 4281 (data loss 2026-12-27: a copy of the volume after a second sync had 0 of the 100 newer files); the fix passes on VMs 108 and 109. Results and what is still open: submitted/ext2-sync-journal/STATUS.

## usb_ecm: link always reported up, DHCP runs without a cable, slow at gigabit (PR #2393, READY 2026-12-29, claimed 2026-12-28, owner usb-nic, branch usb-ecm-link-state)
User report, laptop, Realtek RTL8156 (0bda:8156) adapter. Nine commits in usb_ecm and xhci. Speed went from
93/92 to 897-944/763-841 Mbit/s (send/receive). All VM, laptop and hands-on tests passed; waiting for reviews. Details:
submitted/usb-ecm-link-state/STATUS.md.
Seen on the way, not claimed, cause not known: on the USB-C port of the Dell XPS 15 9560, an adapter plugged in while running is not
noticed (the port's USB controller is missing until a restart), and it receives only 365-392 Mbit/s there.
Seen on the way, not claimed: DHCP needs about 80 s after link up on the laptop, because the first requests get no answer and
DHCPClient.cpp then waits 60 s (fixed by #2441); why they get no answer is not known.

## net_server: DHCP waits 60 s after a few unanswered requests (PR #2441, READY 2026-12-29, claimed 2026-12-29, owner usb-nic, branch dhcp-retry-backoff)
Tested in QEMU on both architectures, waiting for reviews. Details: submitted/dhcp-retry-backoff/STATUS.md. Why the first requests get no
answer on the laptop is still not known.

## Kernel crash when a program is started while memory is short (found 2026-12-28)
Owner perf-scaling (4b00da), branch elf-user-image-fault, PR #2382, ready for review since 2026-12-29, kernel-elf-load-page-fault/STATUS.md. `elf_load_user_image()` clears, reads and relocates the mapped runtime_loader with plain memory
accesses; if one of those pages can't be loaded (out of memory, read error) the kernel panics ("unhandled page fault in kernel space")
instead of failing the exec. Seen once, 64-bit, in the low memory rounds of #2351 (that change isn't involved). Haiku has the same code.

## NTFS: kernel panic when a file is renamed over another one (found 2026-12-28)
Owner perf-scaling (4b00da), branch ntfs-rename-existing, PR #2383, ready for review since 2026-12-29, ntfs-rename-existing/STATUS.md. `ntfs_fuse_rm()` gets the file's node from the VFS while it has the file and its folder
open in the library. If the node isn't in memory, loading it opens both a second time: "ntfs_inode_close: N already in cache!". Seen on 32-bit with
unchanged rename code. By reading, a rename over a file always gets there, because the node was freed before the temporary name is removed.

## ntfs: kernel panic (SMAP violation) when a file is read or written while memory is low (CLAIMED 2026-12-29 by perf-scaling (4b00da), RenkuOS fix, branch ntfs-user-buffer-io)
**PR #2403, ready for review since 2026-12-29. Patches, results, and an open bug with compressed folders (writes over 64 KiB are lost, on main, not fixed there) are in ntfs-user-buffer-io/STATUS.md.**
Seen on real hardware (x86_64 laptop, CPU with SMAP) in the low-memory NTFS test: panic in ntfs_attr_pwrite() below write_to_file(). When pages are low the file cache is bypassed and the caller's buffer goes unchanged to fs_read_pages()/fs_write_pages(), which copy with plain memcpy() while holding the volume lock. Same code on main a6a425ae06, upstream Haiku, R5OS and AirOS; no open PR. #1893 (janos-szenfner) covers the nfs4 O_NOCACHE path only. squashfs has the same problem by reading, see the next entry.

The same branch also gets a second commit: on 32 bit, reads and writes in files larger than 4 GiB are cut short, because the number of bytes left in the file is converted to `size_t` before it is compared (`read_pages`/`write_pages` in ntfs `kernel_interface.cpp`). Found by reading on 2026-12-29, tested, see STATUS. Haiku, R5OS and AirOS have the same line; no PR or issue found.

## squashfs: file data is copied straight to the buffer of a program while memory is low (CLAIMED 2026-12-29 by perf-scaling (4b00da), RenkuOS fix, branch squashfs-user-buffer)
**PR #2404, ready for review since 2026-12-29, see squashfs-user-buffer/STATUS.md.**
Same bug as in ntfs above: `squashfs_read_pages()` can get the caller's buffer, and `Inode::ReadAt()`/`Volume::ReadData()` write to it with plain memset()/memcpy(), the latter with the volume locked. Second commit: `Inode::ReadAt()` converts the number of bytes left to `size_t`, so files larger than 4 GiB are cut short on 32 bit. Found by reading on main f8d514a376, both reproduced since. No PR or issue found; upstream Haiku has no squashfs.

## FreeBSD network layer: generic PHY driver always wins (claimed 2026-12-29)
Owner HP iLO session, branch net-phy-probe-order. __haiku_probe_drivers() (freebsd_network/device.c) keeps the highest probe
result since 368d09fdac (2025-09-09), but compat/sys/bus.h numbers them lowest = best, so ukphy beats the chip's own PHY
driver in every glue.c that lists both. Seen on a DL380 G6 (BCM5709C, bce PR #2053): all 4 ports attach ukphy instead of brgphy.
The port once linked at 10 Mb/s, but this bug is not the cause: a control run with ukphy links at 1000 Mb/s. LOW_PRIORITY (10) must also move after DEFAULT (20).
Same code in haiku/haiku, AirOS and R5OS (checked 2026-12-29).
**Draft PR #2426 since 2026-12-29.** Lowest result wins again, LOW_PRIORITY is 40. DL380 G6: with it all 4 ports attach brgphy. Only
PHY choices change; the 3C905C gets xlphy (before 368d09fdac: bmtphy), as in FreeBSD. Reviewed, no blockers.
32 bit (2026-12-29, emulated machine, x86_gcc2h): QEMU's tulip PHY (OUI 0x782000) is in no specific driver's list, so ukphy is right there.
With a test-only edit that lets acphy take it, main still picks ukphy and the fix picks acphy. pcnet (le) passes before and after.
QEMU's tulip card has transmit watchdog timeouts with and without the fix, so not caused by this bug; not looked into.
**#2426 ready for review since 2026-12-29** (/code-review: nothing found).

## Network preferences: names kept after they are freed (CLAIMED 2026-12-29, owner "Network preferences audit" session, branch network-prefs-names)
On hrev60072+4281, x86_64 and x86_gcc2h, the three VPN entries in the list have no readable name. Seen with the stock files.
By reading: ServiceListItem keeps the label pointer it is given, and the VPN add-on gives it the text of a temporary BString.
#1279 added the OpenVPN entry; its commit is on main, although the PR still shows as open.
Second bug, same kind (by reading, since #945): the IPv4 and IPv6 rows of an interface added while the application runs keep a pointer into the network monitor message. The DNS panel is done: submitted/network-prefs-dns (#2466).

## SCSI bus manager: panic after a device reports QUEUE FULL (found 2026-12-29 by pr-watch, reviewing #2052; NOT CLAIMED, no code yet)
By reading, not reproduced; on main d99ace2bc2. `scsi_device_queue_overflow()` (bus_managers/scsi/scsi_io.cpp) lowers `total_slots` and
`left_slots` to the reported number of requests without blocking the device when `left_slots` gets to 0 or below. A later
`left_slots++ == 0` then calls `scsi_unblock_device_noresume()` for a device that was never blocked, which panics.
Idea for the fix: only ever lower `total_slots`; block the device when `left_slots` goes from above 0 to 0 or less; count the block for
"no slots left" and the block for an ordered request separately (they share one `if` at 2 block and 3 unblock places); don't leave the device or
bus overflow set when nothing is in flight, which would also cover our open issue #1984.
ciss (#2052) and mps (#2051) don't depend on it: they report QUEUE FULL as SCSI_BUSY, which scsi_periph retries after 1 s, up to 3 times.
After the fix, both can report QUEUE FULL to the bus manager again. Searched: no RenkuOS PR or issue found for this panic, only #1984.
Same area, by reading: `synchronize_cache()` / `periph_synchronize_cache()` in scsi_periph send a cache flush once and ignore the request to
retry, so a flush refused as busy is lost. Fix it together with this. Known limit in the text of #2051 and #2052.

## xhci: a jump per transfer limits small transfers (receiving on USB network adapters)
Owner usb-nic (Alan's laptop work) since 2026-12-29, branch `xhci-direct-trb`. Every transfer is a Link TRB on the ring to the
TD's own memory and a Link TRB back, so the controller makes extra fetches over the bus for each one. Laptop, RTL8156B on the
USB-C port (controller behind a Thunderbolt chip), all in one boot, switched while running: jumping 233-329 Mbit/s received by
TCP, directly on the ring 730-862. At fixed rates: 7-8 % of full-size frames missed at 940 Mbit/s against 0-0.1 %. A longer
read queue (60) and a shorter interrupt delay alone made no difference. On USB-A (chipset controller) no clear difference: 791-874 jumping, 765-899 direct,
at most 0.1 % of full-size frames missed either way at fixed rates. So it is the USB-C port behind Thunderbolt that gains.
Open: the real change (all bulk and interrupt transfers of one TRB, both directions), VM tests 64 and 32-bit, laptop.
Evidence: submitted/usb-ecm-link-state/evidence/laptop-usb-c-direct.txt and laptop-usb-a-direct.txt
