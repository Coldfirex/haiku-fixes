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
CLAIMED 2027-01-01: owner session "FFMPEG 9.1", branch ffmpeg9. Target FFmpeg 9.1. Order: (1) ffmpeg9 recipe for
RenkuOSPorts, x86_64 and x86_gcc2 + _x86; (2) decode/encode baseline on 6.1 with the mediaconverter-audit tools and a small
sample set; (3) port the add-on, starting from Errata commit 00e00e313c (Thomas Lindell, FFmpeg 8), then the 9.1 changes;
(4) compare. No media add-on port to 9 found elsewhere (RenkuOS, Errata, R5OS, air/OS, Beacon, Haiku, 2027-01-01).
Overlaps open PR #2370 (AVCodecDecoder). The full mediatest tool comes later.
STATUS 2027-01-01: draft PRs open, Source #2810 and RenkuOSPorts #116. Packages built for x86_64, x86_gcc2 and _x86.
x86_64: stock add-on, branch on 6.1 and branch on 9.1 compared (11 written files, 72 read, no crashes; branch on 6.1 is
identical to stock). haiku_datatranslators builds with both versions. Left: 32-bit add-on and compare, full image,
MediaPlayer, review. Hosting: ports.renkuos.org and renkuports.druware.com have x86_64 and arm64, no x86_gcc2, so
32-bit stays on 6.1 until there is one. Uncompressed RGB in AVI does not decode on 6.1 or 9.1 (old, left alone).
STATUS 2027-01-01 (later): the 32-bit add-on builds against 6.1 and 9.1 for gcc2 and x86. Both compared like x86_64: branch on
6.1 identical to stock, 9.1 differs only in time stamps/seek positions of a few ms and MP3/raw WAV details; no crashes. The
stock gcc2 system failed once to write AAC ("Input contains NaN/Inf"); 100 more runs per setup, gcc2 and x86: 0 failures,
cause not known. Recipe now needs libvpx library 12 or newer. The image also needs newer libiconv, fdk_aac and openjpeg than
the x86_64 list has. arm64 builds take their list from the ports release, so they switch to FFmpeg 9 as soon as ffmpeg9 is
in it: test arm64 first. Review done, no code defects. Left: full image, MediaPlayer, /code-review.
STATUS 2027-01-01 (evening): full x86_64 image with FFmpeg 9.1 built, boots by UEFI in a VM; MediaPlayer plays VP9/Opus,
VP8/Vorbis, MPEG-4/MP3 and MPEG-2/AC-3; 240 random seeks, no crash, WebM seek positions same as on 6.1. Left: 32-bit
package build (haiku_datatranslators, haiku_secondary), /code-review of #2810, hosting, arm64, real hardware.
STATUS 2027-01-01 (night): Source #2810 and RenkuOSPorts #116 are ready for review, all reviews done, no findings left. 32-bit
packages (haiku_datatranslators, haiku_x86) build with 9.1 and 6.1 and need the right libraries. Left: approvals (two for
#2810), hosting of the ffmpeg9 packages (x86_gcc2 has no repository), then the package list entries, arm64, real hardware.
STATUS 2027-01-01 (laptop): tested on real hardware (Core i7-7700HQ, build 4281, x86_64). Add-on compare same as in the VM (40
samples, no crashes). Eight 1080p clips decode to identical frames on 6.1 and 9.1, also without CPU code; H.264/HEVC/VP9 4 to
9 % faster on 9.1, AV1 about the same. MediaPlayer plays all eight, position follows the clock. Left: sound and picture judged
by a person, approvals (two for #2810), hosting, then the package list entries, arm64.
Test coverage reviewed first (media-test-coverage.md): the suite covers encoding and MediaConverter well but not
decoding real-world files, seeking, timing/metadata, damaged files or MediaPlayer, and has no baseline/compare.
Proposed: differential harness + FATE corpus + crash catching before the update.
Discussion draft for the team: ffmpeg-update-discussion.md (+ -LINK.txt, prefilled Proposal issue). Posted as issue #1172, no replies yet.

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

## QEMU 11.2 port for 64-bit (user request, 2027-01-01; owner HP iLO (alan-be) since 2027-01-02, branch qemu-11.2)
DECIDED (user): 11.2.x for 64-bit, 32-bit keeps the 8.2.2 recipe (QEMU 11.0 removed 32-bit hosts). Port on 11.2.0, publish
with 11.2.1 or later. Ask before falling back to 11.1.x.
- 2027-01-02: 11.2.0 builds on hrev60072+4859 with the HaikuPorts packages. NVMM is found.
- Still needed from 8.2.2: nanomips integer types, EPROGMISMATCH, NVMM detection, no PIE. Not needed: loadavg, libgcrypt,
  mkvenv, notify.
- NEVER link with -pie: ld turns thread-local variables into static TLS (local-exec), which we do not have, and they
  land on the thread's stack. QEMU's tests failed at random (RCU and aio assertions). A 40 line program shows it: thousands
  of threads are fine without -pie, the first few are corrupt with it. This hits any port that uses -pie and __thread.
  Not looked at: whether our gcc or ld should refuse or ignore -pie.
- 2027-01-02: window and sound rewritten (C++ files with only Haiku API, C files with only QEMU API). By hand in software
  emulation: text, typing, mouse grab, full screen, mode switch, resize, close, console scrolling, four sound setups start
  and stop. Not checked: whether sound from a guest can be heard.
- 2027-01-02, full test run: unit 100 OK, 5 failed, 3 skipped. qtest x86_64 67 OK, 1 failed (migration-test, in its first
  TLS case), 3 skipped. Fixed on the way: QEMU with sound did not end after quit; accept() in the tests gives ETIMEDOUT;
  accepted sockets inherit the listener's receive timeout (as on BSD, not on Linux).
- TLS fixed: QEMU is built with positive error numbers and handed EAGAIN to GnuTLS, which checks for the negative one. With
  the fix migration-test passes (11 OK, 1 skipped), and test-crypto-tlssession 19 of 19 once its link() calls are replaced.
- Unit tests that fail for other reasons: no link() on BFS (test-crypto-tlssession, test-crypto-tlscredsx509, test-io-channel-tls), sign of
  strtod("-...") underflow (test-cutils), stdin on /dev/null (test-char).
- The package must be built with #2618 (libposix_error_mapper.a): 11 of 80 parallel starts hung without it, 0 of 160 with it.
- 2027-01-02, packages: the recipe builds 8 packages (15 machine types) with the strict policy check. Installed in a VM: all
  programs start, NVMM is listed. A RenkuOS guest in software emulation boots to the desktop and powers off cleanly.
- 2027-01-02, laptop (i7-7700HQ, stock 4281 + the #2796 driver and library), NVMM, 64-bit guests: 1, 2 and 4 CPUs compile for
  60 s with identical results, copies match, clean shutdown; 15 of 15 start/stop rounds; USB stick plugged and unplugged 10 of
  10, contents right; speed equal to 8.2.2 (compile, process starts, disk writes, 6 runs each). No host problems.
- A PCIe network card plugged behind a root port is there for QEMU but does not show up in the guest (2 of 2). Cause not known.
- Live snapshots: QEMU refuses them with NVMM ("Migration not supported"), as 8.2.2.
- Left: a guest on the HP server, disk snapshots of a guest that is off. Check HaikuPorts for an open QEMU pull request again
  before submitting.

## ssh to a guest with one CPU: a command that ends at once never returns (found 2027-01-02, not claimed)
`ssh guest true` hangs 12 of 12 times with 1 CPU (hrev60072+4281, QEMU 8.2.2 and 11.2.0), 0 of 12 with 2 or 4 CPUs; `sleep 1`
always returns. sshd never sends the exit status. By reading only: sshd blocks SIGCHLD except in ppoll(), and ppoll() leaves
its temporary mask in place, so the signal can come before the wait. Open PR #2834 (atomozero) restores the mask; not tested
against this. The same guest shows a load average in the hundreds of thousands (cause not known).

## Power button during desktop start: start and shutdown wait for each other (found 2027-01-02, nobody works on it)
Press the power button (or call shutdown) while app_server starts the desktop: black screen for good, ssh still works.
- registrar main thread: Registrar::_HandleShutDown -> ShutdownProcess::Init -> BServer::InitGUIContext waits for app_server.
- app_server main thread: Desktop::Init -> _LaunchInputServer -> BRoster::_AddApplication waits for the registrar.
Seen 2 of 2 times in a slow guest (software emulation) on hrev60072+4859; the same guest powers off in 8 s once the desktop
is up. Stacks were taken in the kernel debugger. Not checked: open PRs, upstream Haiku.

## Ports: libvpx 1.17.0 (user request, 2027-01-01)
CLAIMED 2027-01-01: owner session "FFMPEG 9.1", RenkuOSPorts branch libvpx-1.17. Replaces the libvpx1.16 recipe (same library
major version, 12.1 instead of 12.0). Nobody else has it (RenkuOSPorts, HaikuPorts checked). Builds on x86_64 and x86, then
a VP8/VP9 check with FFmpeg 6.1 and 9.1.
STATUS 2027-01-01: RenkuOSPorts #117 is ready for review. Builds on x86_64 and x86, VP8/VP9 checked with FFmpeg 6.1 and 9.1,
update from 1.16 with pkgman and vpxenc/vpxdec checked on x86_64. Both reviews done, no defects in the recipe. Left: merge.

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
merged/fat-extendfile-flush-deadlock/: stock deadlock under low memory (cp in extendfile -> vn_fsync_buf ->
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
**2026-12-29:** #1772 fixed the EINTR but made Ctrl-C slow (23-36 s for 8 GiB); follow-up claimed by perf-scaling (4b00da), branch file-cache-fill-fatal-signal, see file-cache-fill-fatal-signal/STATUS.md (PR #2434, ready for review 2026-12-30). The branch also gives each FAT file a lock that keeps other size changes out while a growing file is filled.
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
- F19: page faults of one team's threads collapse (laptop: 613k/s with 1 thread, ~165k/s total with 2-8). Measured: it is the page table lock of the address space, not the page allocator. Next: the air/OS VM port (see "Ports of air/OS kernel scaling fixes", item 3). 2027-01-01, main + the debug mutex fix, 8 virtual CPUs: 4 threads 509,000/s, 8 threads 34,000/s, 8 processes 637,000/s; being profiled.
- F24 follow-up: registrar timer_thread cost per message (BList::IndexOf over all runners, EventQueue memmove per firing); limits 1000 runners x 10 ms even with #1370.
- F25 (nice-19 hogs slow program start 15x): decided 2026-12-13 to record only (floor fix starves niced threads; #1274 does not cover it). #978, #1105 and #1274 are MERGED (checked 2026-12-31), so this is due: rerun the shell-loop + forklat test with two nice-19 cspin (results/vm108-f25-sched-kernels.txt).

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
- fat-fsync-nested-read-deadlock: RenkuOS #2625 READY, waiting for approvals; owner perf-scaling.
- fat-cluster-double-free (66a8e8173c), fat-hdd-write-eio (hf folders of those names):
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
early SIGALRM and no timer change. Chain (strace in merged/stress-ng-early-exit/strace-hit.txt):
(1) a fifo reader that opens O_RDONLY|O_NONBLOCK before the writer gets POLLHUP at once (fifo.cpp Inode::Select():
B_SELECT_DISCONNECTED while fWriterCount == 0) and, since #1407, read() = 0, so it exits with status 0;
(2) its SIGCHLD (default action: ignore) interrupts the writer's blocking open(O_WRONLY) with EINTR (signal.cpp
send_signal_to_thread_locked() interrupts for SIGCHLD even when blocked; _user_open() does not restart); stress-fifo
treats EINTR as a quiet stop;
(3) the writer SIGALRMs its readers, and a reader's handler zeroes max_ops in the shared stats of EVERY stressor
(stress_continue_set_flag(false) -> stress_bogo_max_ops_zero()), so pipe and the other fifo stop too (pipe after its
1 s re-alarm). Proof without stress-ng: merged/stress-ng-early-exit/fifoeintr.c, laptop stock 3596, 3/3: open
EINTR after 0.10 s with SIGCHLD ignored; reader poll revents 0x80 (POLLHUP), read 0.
Two fixes, separate PRs: A fifo-reader-no-early-hup (fixes the symptom; Linux pipe_poll w_counter, FreeBSD
pipe_wgen); B signal-ignored-no-eintr (POSIX: EINTR only for a caught signal; Linux drops ignored signals at send).
CLAIMED 2026-12-24 by nvmm-audit (alan-be) (user decision), branch stress-ng-early-exit (fix branch fifo-reader-no-early-hup, PR #2050 MERGED 2026-12-31 UTC as 8eda168d, folder merged/stress-ng-early-exit), starts after bfs-repair-growing-files. First reproduce (first stress-ng run after a boot, many boots, VM + laptop) and find the cause (bfs-reset suspects a clock step after boot vs stress-ng's time check) before any fix.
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
   Branch port-mutex-spin. PR #2055 READY since 2027-01-01 (320fc8d0e4 on main a9d43d758f), needs two approvals.
   Measured 2027-01-01 with 8 virtual CPUs (G6 VM, level 1, page faults/s): without #2055 about 400,000 with one thread and 6,000 with
   two; with it about 400,000-500,000 up to 4 threads, 230,000 with 5, 90,000 with 6, 24,000 with 8. It falls because every unlock
   wakes another sleeper although one is on its way already: with one wake-up at a time a test kernel makes 165,000-195,000 with 8 threads.
   CLAIMED by perf-scaling (4b00da), as a second commit of #2738 (branch mutex-spin-kdebug), debug and release mutex.
   Follow-up: air/OS efabfee08d (2026-12-24) does the same for rw_lock.
   CLAIMED 2027-01-01 by perf-scaling (4b00da), branch rwlock-compete (on top of #2738), draft #2831. On a G6 VM with 8 CPUs, 8 processes that
   create and delete areas manage 1,500/s together, one alone 128,000/s. Kernel debugger samples: nearly all queued for the "areas tree" rw_lock;
   with fork + exit for "area->cache". The lock is handed to a sleeping writer, so every use costs a wake-up.
 - CLAIMED 2027-01-01, perf-scaling (alan-be), branch mutex-spin-kdebug (on top of #2055): the same for KDEBUG
   kernels (level 2, the x86 nightlies), which #2055 leaves alone. Page faults from 2-4 threads, G6 VM: about
   3,300-3,500/s at level 2 and 3,500-3,900/s at level 1 without #2055, 396,000-472,000/s at level 1 with it.
 - CLAIMED 2027-01-01, perf-scaling (4b00da), branch vm-anon-cache-init (own PR, base main, draft #2782): when VMCache::Init()
   fails for lack of memory, the cache is deleted with unset members (anonymous caches) and a reference count of 1 (all). Crashed a test VM at low memory. Same code in Haiku, R5OS and air/OS.
3. VM scalable faults, page allocation and page daemon: airos-works/haiku c904deeeba (#97-#100), 16 files,
   +1643/-142. Overlaps my VM PRs (#1593 merged, #1756, #1779 merged 2026-12-24): merge carefully. Branch port-vm-scalable.
   2027-01-01 (perf-scaling): looked at, no code yet. A dry merge onto main e6c9090206 conflicts in vm.cpp (6), vm_page.cpp (2) and the
   arm64 map; x86_64 merges. It is four changes in one commit, so it becomes separate PRs, in this order:
   a. page allocation: per-CPU stocks of free pages, per-CPU count of mapped pages (vm_page.cpp)
      DROPPED 2027-01-01, no PR: ported and measured on the G6 VMs on top of the debug mutex fix, with 2, 4 and 8 CPUs (equal fresh boots).
      No more page faults per second (8 CPUs, 8 processes: 637,000 without, 576,000 with; 8 threads 34,000 and 31,000), and searches for
      a contiguous run took 3-7 times as long (1 MiB, 8 CPUs: 3-5 ms without, 13-21 ms with). The pauses that let others allocate during a
      search cause that; without them searches are as fast as on main, but there is still no gain. Local branch vm-page-stocks.
   b. vm_area_get_locked_cache() without the global lock. Main has gAreaCacheLock (not static any more): check every user of it.
      MEASURED 2027-01-01, no PR for now: with per-CPU reader counts in front of it, page faults are no faster (8 CPUs, 8 processes: 606,000/s
      without, 591,000/s with). fork + exit with 8 processes went from 66 to 131/s, but that is the rw_lock queue above, to be fixed there.
   c. faults: fault-around and read-around for files, whole 64 KiB windows for anonymous memory (F19). Measured 2027-01-01: a fixed 16-page window for anonymous areas is not worth a PR in this form; a window that grows with sequential touching might be. Keep main's handling of a page that
      was removed while it was read (area cut meanwhile).
      CLAIMED 2027-01-02, perf-scaling (4b00da), two PRs: branch fault-truncate-deadlock (first, base main: a page fault that reads a page of a
      mapped file and a truncation of that file can wait for each other; air/OS 20b999f9be), then branch vm-read-around (read up to 1 MiB around
      the fault). Measured on stock, G6 VM: an uncached 64 MiB file takes about 12 s through a mapping, 1.1 s with read(): one disk request per page.
   d. page daemon ageing without TLB shootdowns.
   2 MiB pages last, if at all: opt-in only, and the arm64 part overlaps the open #1455, #2129 and #1560 (DruSatori).
   #2669 (pm-rxtech, clones of copy-on-write memory) is open in the same area. Before each part: read air/OS's later fixes to it
   (84f6d7e535, 05b7ebf00c, 20b999f9be, 420f49bba9 and others) and measure F19 on a build with #2055.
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
merged/stress-ng-early-exit/fifoeintr.c check 1). send_signal_to_thread_locked() interrupts any B_CAN_INTERRUPT wait
for a pending signal that is not blocked, and for SIGCHLD even when blocked; only syscalls that call
syscall_restart_handle_post() restart, so open() and others return EINTR. POSIX XSH 2.4.3 / errno EINTR: only for a
caught signal. Linux sig_ignored() drops it at send time; wait_for_child() here has its own condition variable. Haiku has
the same code. Signal core, §4: careful review of sigwait/sigsuspend/wait paths first.

### FAT: short-write undo can cut off a concurrent writer's data (UNCLAIMED)
Found by KevinAdams05 reviewing #1772 (2026-12-24). dosfs_write() copies without the node lock; if a write falls short while a second writer writes into the part the first write grew, _dosfs_undo_grow() truncates that part, the second writer's data with it. Needs a way to tell whether another write reached the grown part before undoing (e.g. a per-node write generation taken under the node lock); holding the node lock over the copy deadlocks with the page writer. Listed in #1772's Known limits. Not claimed by anyone yet.

### block_cache: bound the dirty-block walk in _GetUnusedBlock() (RELEASED by perf-scaling 2026-12-25: measured, not worth a change)
Under low resources every NewBlock() walks the unused list past all dirty (non-journal, e.g. FAT) blocks with the cache lock held; on 32-bit VM 109 a FAT churn run did 13-35 M skips and up to 14033 full walks that found nothing (details: abandoned/block-cache-unused-followup/STATUS.md). The skip was added by #1933 (mine). Timing runs queued (bf3-108 x86_64, ff3-109 32-bit). Fix will go into #2054 (branch block-cache-unused-followup) or its own branch block-cache-dirty-walk if it grows; nothing coded yet. 2026-12-25: timing done: 32-bit worst case 0.3 s cache-lock time per 24-min run (longest call 4.7 ms), x86_64 under 10 ms; not worth a change, claim released, nothing coded.
- Debugger TEAM_DELETED lost under strace -t -T: CLAIMED 2026-12-25 by nvmm-audit (alan-be), branch debugger-team-deleted-lost, PR #2130 MERGED 2026-12-31 UTC as ed13035c (record: merged/debugger-team-deleted-lost/STATUS). Checked: Haiku, air/OS, R5OS have the same zero-timeout write; no RenkuOS PR touches it: user_debug_team_deleted() (and thread_deleted) in src/system/kernel/debug/user_debugger.cpp write to the debugger port with a zero timeout; under strace -t -T the 10-slot port is often full, the message is dropped and strace waits forever. Stock 3596: 9/10 hangs with stress-ng --fifo 4 --pipe 4 -t 20 under strace -t -T (t398). Evidence: merged/stress-ng-early-exit/STATUS. Haiku has the same code.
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

## Scheduler: a woken real-time thread can wait for a busy CPU while others run lower priorities (found 2027-01-01, unclaimed)
Found by perf-scaling (4b00da) while testing #2738. Test (kernel driver, 8 CPUs, x86_64 G6 VM): a priority 110 thread keeps one CPU busy
without a pause, priority 90 threads keep the others busy, and a priority 99 thread is woken through a semaphore. Main (hrev60072+4859):
it was still not running after 500 ms in 16 of 60 tries; at priority 115 never (0 of 60). In each late case it was ready, and it ran
within 0.25 ms once the 110 thread paused, on the CPU of that thread. No other CPU took it over. Not a locking problem. Cause in the
scheduler code not traced, no fix started. Test and output: mutex-spin-kdebug/evidence/busy-realtime-thread-probe.*

## SMP/debugger leftovers from the 2026-12-12 audit (unclaimed)
Investigated by reading on 2026-12-12 (smp-audit/README.md), split out of the 2026-12-25 scheduler audit as not scheduler code:
debug.cpp:875 sCPUsTrapped count; invoke_smp_msg() with haltCPU NULL; x2APIC ICR write barrier. None reproduced or fixed.

## Audit of the kernel slab allocator (user request, 2026-12-25)
CLAIMED 2026-12-25 by nvmm-audit (alan-be). Correctness audit of src/system/kernel/slab (object caches, depot, MemoryManager,
malloc front end). Plan and findings: slab-audit/STATUS. Performance/scaling of slab (TODO) stays separate.
Fixes CLAIMED 2026-12-25 by nvmm-audit (branches in my worktrees, drafts once code exists):
- F1 slab-maintenance-init (MERGED #2181, 09f63219, 2026-12-29): maintenance queue re-constructed after vm_init queued the page mapping caches (Slab.cpp).
- F2 slab-maintainer-flags (MERGED #2182, 90ed845e, 2026-12-31 UTC): failed resize leaves cache flags set; low-memory handler deletes under sMaintenanceLock.
- F3 slab-area-commit (MERGED #2183, a6a425ae, 2026-12-29): _MapChunk/_FreeArea commit accounting (page count added to bytes, KDEBUG assert).
- F4 slab-hash-shrink-nowait (MERGED #2184, a59ce1e1, 2026-12-29): hashed cache table shrink waits for memory on the free path.
- F5 slab-lowmem-loop (MERGED #2223, 321a23f6, 2026-12-29, nvmm-audit): object_cache_low_memory() never ends when the cache it uses as end marker is deleted during the pass (= S1; e.g. a block cache at unmount). Haiku and air/OS have the same loop. S11 not included.
- F6 slab-lowmem-wakeup (MERGED #2224, fd164f6b, 2026-12-29, nvmm-audit): object_cache_low_memory() queues a cache whose reserve was asked for during the pass, but does not wake the maintainer. Haiku, air/OS, R5OS: same.
- F7 slab-resize-kernel-lock (READY #2233, kernel-slab-disk; 2026-12-30: rebased, head 62559fde6f, tested on 64- and 32-bit VMs; d923ae34b9 also on the laptop; needs approvals): deadlock between a thread that adds slabs to a cache and needs a new slab area (kernel address space lock) and a thread that holds that lock and waits for the first one in object_cache_reserve_internal() (= Q5). Haiku, air/OS, R5OS: same code.
- F8 memory-type-lock-alloc (nvmm-audit): x86 arch_vm.cpp allocates and frees with sMemoryTypeLock held, which can deadlock with a thread that has the kernel address space locked and sets a memory type. PR #2305 (96301950f3), ready for review since 2026-12-28; #2233 has to be merged first. t470 (x86_64), t471 (32-bit), t512 (laptop): forced deadlock on the kernel without it (VMs), none with it. t530 (x86_64) and t529 (32-bit): forced race for the arrays, 6 x 1800 rounds each, 0 failed. An earlier version of that test failed in 2 of 6 runs on 32-bit, because it waited for a thread that had already ended (mistake in the test). Left: approvals. Haiku and air/OS: same.
- Depot full/empty counts: user chose to port air/OS ea7797773e (perf-scaling, see "Port air/OS ea7797773e" below).

## Port air/OS ea7797773e: slab per-CPU depot stores + slab area bitmap (user decision 2026-12-25)
CLAIMED 2026-12-25 by perf-scaling (4b00da), branch slab-depot-percpu (port of airos-works/haiku ea7797773e,
jmgasper, 2026-12-24). Includes the depot full/empty count reset found by slab-audit. Touches slab/MemoryManager.cpp/.h
and ObjectDepot.cpp/.h. Stacks on / rebases onto nvmm-audit's slab-audit F1-F4 (they land first). Status:
slab-depot-percpu/STATUS. PR #2180, ready for review since 2026-12-30.

## FAT: a new file reads back as zeros or another file's data (found 2026-12-25)
CLAIMED 2026-12-25 by perf-scaling (4b00da), branch fat-dirbuf-test (TEST ONLY so far). stress-ng dentry --verify next to
revio/hdd/fallocate at vm 60%: wrong 8 bytes in 3 to 5 of 8 parts, with and without #2056 (merged/fat-extendfile-flush-deadlock/
STATUS). Suspect: vfs_bio.c gives each thread its own copy of a directory cluster and writes the whole copy back, so
neighboring entries go back to an old state. air/OS fixed that in 498fe31b93 (2026-12-25, only changed bytes written
back). 2026-12-26: more likely a signal during write(), which #1772 (merged 2026-12-28) handles (test gq-108.sh running; see STATUS). Related air/OS 2f0ac0b02c (sync()
hang): check whether RenkuOS 94730af46f already covers it. Files: fat/bsd/kern/vfs_bio.c, bsd/sys/buf.h,
kernel_interface.cpp (dev_bsd_node_uninit).

## bfs: checkfs misses shared blocks whose free is still pending (CLAIMED 2026-12-25, owner bfs-reset, branch bfs-check-pending-frees)
2026-12-26 07:20 OPENED as #2226 (v5, aa24de48d2), MERGED 2026-12-31 UTC as 3cb3fa6f. See merged/bfs-check-pending-frees/STATUS. The text below is the history.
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

## bfs: checkfs repair leaks a deleted file that is closed during the check (PR #2279, #2073 merged 2026-12-29: rebased, VM and laptop tests passed, ready for review 2026-12-30, owner bfs-reset)
Already on main; found by review from reading only, not reproduced. A file is deleted but still open when checkfs starts, and is closed during the check. FileSystemVisitor then
holds the last reference, so bfs_remove_vnode() runs in the checking thread (which owns the journal and allocator locks) and frees blocks already marked in the check bitmap.
Effect: a check-only run counts wrong; a repair writes the blocks back as used, so they leak until the next repair. No lost data. #2049 does not cover it (tracks allocations only).
Careful: a freed run can also belong to another visited file on a damaged volume, so its bits cannot simply be cleared. Idea: keep the reference until the check ends.
First step: reproduce it (close the file while checkfs visits a large volume).
Fix written 2026-12-26 (local 965b61744d, +12 -1 in FileSystemVisitor.cpp): the check keeps its references to deleted nodes until it has ended. Test crm.sh closes the nodes right after the check has started; runs queued on VM 108 + 109 (main against the fix).
Not in Haiku, air/OS or R5OS (same code there), no RenkuOS PR has it. #2049, #2090, #2226 and #2073 merge cleanly with it. It must merge after #2073.

## bfs: a second checkfs skips the bitmap repair after a failed bitmap write (CLAIM DROPPED 2026-12-26 by bfs-reset: #2090 fixes it)
Already on main; found by review from reading only, not reproduced. A repair sets SuperBlock().used_blocks before it writes the bitmap. If that write fails and no block is missing, a second checkfs on the same mount sees
matching counts and does not repair the bitmap. Related: #2049, #2090, #2226 (same function; whichever merges later is rebased).
Result 2026-12-26 (by reading, not run): real on main, but #2090 (c9d6055560) already covers it: BlockAllocator::RebuildGroups() counts used_blocks anew from the bitmap after the write, also when that failed. No separate PR.
A small fix for main alone (+5 -3, set used_blocks after the write loop) and a test script are kept locally, only for the case that #2090 is not merged.

## Hash tables resized with a waiting malloc() under a lock: siblings of the vnode table (#2232, merged 2026-12-28)
Block cache tables: see block-cache-hash-no-wait/STATUS.md. Swap hash table (VMAnonymousCache.cpp): checked 2026-12-29 by reading, no change needed. swap_hash_resizer() allocates without sSwapHashLock and only
swaps the tables under it, and all swap block allocations under the lock use CACHE_DONT_WAIT_FOR_MEMORY.

## btrfs, exfat, nfs4: file_cache_create() result stored unchecked (NOT DONE, noted by perf-scaling)
The FAT part is merged as #2563, see merged/fat-null-file-cache. By reading, these three have the same pattern. iso9660 is merged as #2271; ntfs is PR #2272 (open). An nfs4 patch is in fs-null-file-cache, not yet run against a server; exfat got write support with #1309 (merged), so check it again on current main.

## ATA subsystem: full audit (user request, 2026-12-26)
PR #2595 (ata-audit A3, branch ata-reset-timeout): both review points done and pushed 2027-01-01 (8e6eaf2117, HP iLO), waits for review. PR watcher follows it.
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


## Disk I/O fails with "Out of memory" under low memory (found 2026-12-26, CLAIMED by perf-scaling (4b00da), branch wired-range-low-memory)
Laptop syslog, low memory run of 07:09: "nvme_disk: failed to lock memory: Out of memory", then "could not read block ...: I/O error",
"could not read inode", and ls prints "General system error". lock_memory_etc() allocates its VMAreaWiredRange for a kernel buffer with
HEAP_DONT_WAIT_FOR_MEMORY at normal priority; with few free pages that fails, and with it the whole read or write. Same code for every
disk driver (IOSchedulerSimple, nvme, IOCache, scsi), so block cache and BFS log writes can fail this way too. Not in this run: seen for
reads only. Same code in Haiku, air/OS and R5OS; no PR found. Idea: VIP priority for that allocation, maybe a reserve. To check: what a
failed log write does to the volume. Separate, small: BPlusTree::_SeekDown() returns B_ERROR for any failed block read.

## File systems: file_cache_create() result not checked (iso9660, nfs4; ntfs frees a published node) (claimed 2026-12-26 by perf-scaling, started, branch fs-null-file-cache; iso9660 #2271 merged 2026-12-30, ntfs #2272 open)
One commit per file system; exfat got write support with #1309 (merged), so check it again on current main. Written, tests next. Details: fs-null-file-cache/STATUS.md.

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

## block_cache prefetch: the prefetcher leaks when its request can't be set up (CLAIMED 2026-12-30 by perf-scaling, branch block-cache-prefetch-leak, PR #2528, ready for review)
Follow-up to #2287 (merged 2026-12-30, merged/block-cache-prefetch-busy), noted there by 12akakor. One line in BlockPrefetcher::ReadAsync(), see block-cache-prefetch-leak/STATUS.md. Tests on VM 108, VM 109 and the laptop passed; waits for 2 approvals.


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

## block_cache: a failed write in block_cache_discard() panics (CLAIMED 2026-12-27, owner bfs-reset, branch block-cache-discard-write-error)
By reading, NOT reproduced yet: block_cache_discard() ignores the error of its write, then ASSERTs that the block has no previous transaction. BFS calls it for every allocation, and ext2 will with ext2-discard-blocks, which waits for this. Same code in Haiku, air/OS and R5OS; no RenkuOS PR or issue. No overlap with #2054 and #2287 (other functions).
Now part of PR #2401 (ready): the function returns an error, and the file system aborts the transaction. See submitted/block-cache-discard/STATUS.

## block_cache: wrong block counts after cache_detach_sub_transaction() (CLAIMED 2026-12-29, owner bfs-reset, branch block-cache-discard-v2)
By reading, NOT reproduced yet: a block that is discarded and used again in the sub transaction is counted for both transactions, so the old one is never reported as written and its log space is not freed. Blocks that were empty before the transaction get lost for the new transaction, or fail an ASSERT().
Existing fixes: air/OS 636cf4a760 (2026-12-24) corrects the counts as part of a larger change that makes starting a sub transaction faster. Haiku has the old code; R5OS was not checked, its file was not found at the usual path. No RenkuOS PR or issue found.
A small fix with new block_cache_test cases exists locally. Decided by the user 2026-12-29: the small fix now, with credit to air/OS; its faster sub transactions as a separate PR later. REPRODUCED 2026-12-29 on VM 108 with block_cache_test and the old code: the old transaction has 0 blocks instead of 1 after a block was changed and discarded in the sub transaction. The fix passes there. DRAFT PR #2401, see submitted/block-cache-discard/STATUS.

## block_cache_sync() returns B_OK while blocks are still being written (noted 2026-12-29, bfs-reset, nobody works on it)
BY READING, fits a laptop log: block_cache_sync() skips blocks for which CanBeWritten() is false, also those that the block writer is writing right now (busy_writing), and does not wait for them. If that write then fails, the sync has already returned B_OK. Seen when a real USB stick with ext4 was pulled during the write back (2 of 5 rounds, merged/ext2-sync-journal/laptop-usb-pulled-fixed.txt): the block cache logged "could not write back", but the sync of the unmount reported no error. All file systems with a block cache are concerned. Possible fix: wait for the busy blocks before returning, and return their error. Not checked yet: other systems, open PRs.

## unmount can hang after a USB disk was pulled (noted 2026-12-29; cause found 2026-12-30, fixed on main by becb01cb01e, owner bfs-reset)
SEEN 2026-12-29 with an emulated USB disk (ext4, VMs 108 and 109): unmount does not return within 90 s. On stock 4281 and with #2375 in the round with nothing to write (2 of 14 rounds each), with the fs_unmount() test change in 4 of 14. The syslog of all these rounds has "usb_disk: sending the command block wrapper failed: Operation canceled" and control pipe timeouts, but some rounds that did not hang have them, too. No stack traces were taken. SEEN with BFS as well, 2026-12-30 (main 710fed69985 with #1855 and #1916, disk pulled during cp -r, VMs 108 and 109): the unmount or the copy never returned in 1 of 20 rounds, and the volume stayed mounted ("busy") in 1 more; with #2535 and #2401 added 5 and 4 of 24 (without them 8 of the 20 rounds ended in the log-full panic instead, so the numbers cannot be compared directly). One syslog repeats "fs_unmount(): inode N is still referenced". STACK TRACES 2026-12-30 (BFS, main 710fed69985, disk pulled during cp -r, VMs 108 and 109): with #1855 and #1916, 5 of 20 rounds hung or stayed mounted (8 more ended in the log-full panic); with #2535 and #2401 added, 10 of 24 (no panic). In 14 of these 15 rounds, in both builds, the page writer of the pulled disk waits in PageWriterRun::Go() for a write that never completes. It holds a reference to the file, so fs_unmount() waits in its loop ("inode N is still referenced"). The 15th round had no such page writer and is not explained. CAUSE FOUND 2026-12-30 for the BFS rounds, already fixed on main: the test systems still had the usb_disk of stock 4281 (the test packages replace only the kernel and the file system). When the disk is gone, that driver refuses I/O requests without finishing them, so the page writer waits forever in PageWriterRun::Go(), keeps its reference to the file, and fs_unmount() waits for it. main's driver finishes them (becb01cb01e, Haiku bca6295d0c). An earlier version of this note ruled that out because main notifies; the installed driver does not call notify_io_request(). Test kernel that lists unfinished page writes, disk pulled during cp -r: old driver (VM 108, 14 rounds) refused requests in 3 rounds, and exactly these requests never ended, 3 hangs; main's driver (VMs 108 and 109, 28 rounds) refused some in 5 rounds, 0 hangs, 0 panics (submitted/bfs-log-space-no-panic/evidence/). The "15th round" was a stalled ssh login: the volume was already unmounted and nothing was waiting. Such a login got no answer for 150 s in 5 of 86 rounds, cause not known. NOT CHECKED: the ext4 hangs of 2026-12-29 with main's driver; they are probably the same. For USB pull tests, put usb_disk of main into the test package as well.


## ext2: journal recovery replays nothing that RenkuOS wrote (CLAIMED 2026-12-27, owner bfs-reset, no branch yet)
BY READING, not reproduced yet: the commit block gets the sequence number after the one of its descriptor block, so the scan stops before the first commit. Linux and e2fsck would stop there as well. SHOWN on stock 2026-12-27: with checksums in the journal (which Linux turns on when it mounts a metadata_csum volume), the journal superblock is "corrupt" for e2fsck after five transactions and a NORMAL unmount, and in copies of the mounted volume; e2fsck can repair it; fChecksumEnabled is never true, so the checksum is not updated. Also: _CountTags() uses a wrong tag size, and with several descriptor blocks the first commit block is written over the second descriptor.

## vfs: a forced unmount gives up when the sync at its start fails (CLAIMED 2026-12-27, owner bfs-reset, branch vfs-force-unmount-sync-error)
REPRODUCED 2026-12-29 with an emulated USB disk that is pulled (ext4, VMs 108 and 109, merged/ext2-sync-journal/vm10?-usb-pulled-*.txt): the volume stays mounted for good, later unmounts fail with "General system error", 4 of 14 rounds on stock 4281, 9 of 14 with #2375 (stock panicked in 8). Also with a real USB stick on the laptop (2 of 5 rounds, build with #2375, 2026-12-29). With the one-line change below as a test: 0 of 14. Still parked, see below.
By reading: fs_unmount() returns the error of fs_sync() before it looks at B_FORCE_UNMOUNT, so a volume on a removed device stays mounted. Named as "not in this PR" in #1916 (DruSatori), seen in its stress runs; air/OS already has the fix (airos-works/haiku#222). ext2 hides the error today; ext2-sync-journal would return it, so that branch waits for this one. Needs a test with a USB disk that is pulled (VM 110 or 108), with #1916, #1892 and #1855 in mind.
PARKED 2026-12-27 after a code review (all by reading): the one-line change alone isn't safe. (1) fs_sync() also fails with B_BUSY while the volume is being unmounted; a second forced unmount would then keep a root vnode reference and wait for sMountOpLock, while the first one waits for that reference. (2) KPartition::RemoveChild() holds the disk device manager lock while it unmounts, against the lock order of fs_mount(); #1916 changes this. (3) FAT marks the volume clean, though writes failed. (4) BFS and ext2 delete the journal before block_cache_delete() can write its last blocks. Do it after #1916, and only ignore errors of the sync itself. ext2-sync-journal no longer waits for this: it returns only the first of several failures.

## ext2: writing into a hole of a sparse file panics (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-write-hole)
REPRODUCED 2026-12-27 on stock 4281 (laptop guest): 7 bytes written into a hole of an ext4 file made with e2fsprogs, then sync: "PANIC: sparse write attempt" (vfs.cpp, common_file_io_vec_pages(), from ext2_write_pages()). ext2 cannot fill holes. main has the same code; Haiku, air/OS and R5OS have no check either; no RenkuOS PR or issue found. Plan: refuse such writes with an error. Filling holes would be a separate feature.

## ext2: the count of unused inodes is never updated for an empty block group (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-unused-inodes)
FOUND 2026-12-27 with e2fsck on images of a test with 4100 inodes (VM 108, main + my ext2 fixes; the code is the same on main, Haiku, air/OS and R5OS): in InodeAllocator::_AllocateInGroup() "InodesPerGroup() - UnusedInodes() - 1" underflows if all inodes of the group are unused, so the count stays. e2fsck reports the files of such groups as "in the unused inodes area"; e2fsck -p corrects it, no file was lost. By reading Linux code from memory, not tested: if Linux has not finished its lazy initialization of the inode tables, it could zero inodes that are in use. Also: _InitGroup() doesn't set the padding bits of the inode bitmap, and its errors are ignored.

## ext2: removing or shortening an extent file with a hole never ends (CLAIMED 2026-12-27, owner bfs-reset, branch ext2-shrink-holes)
REPRODUCED 2026-12-27 on stock 4281 (ext4 file with a hole, made with e2fsprogs: truncate() did not end within 30 s, rm not within 40 s, and creating another file on the volume was blocked): ExtentStream::Shrink() counts down by the lengths of the extents only. With a hole, no entries are left while blocks still seem to be there, and the loop never ends, with the transaction open. Also for files with an extent of length 0 (see ext2-extent-length). Enlarge() also joins a new extent with the last one if only the physical blocks are adjacent, though there can be a hole between them. Needs ext2-write-hole and ext2-extent-length first. Not covered: appending to a file with blocks preallocated past its end can add an overlapping extent (by reading, older bug).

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

## USB network adapter on the Dell XPS 15 9560: leftovers (NOT CLAIMED, causes not known)
The usb_ecm and xhci fixes are merged as #2393, see merged/usb-ecm-link-state/STATUS.md; the speed on the USB-C port is #2589, see below.
- On the USB-C port, an adapter plugged in while running is not noticed (the port's USB controller is missing until a restart).
- The first DHCP requests after link up get no answer. The wait of 60 s after that is fixed by #2441 (merged).

## ntfs: files in a compressed folder can't be written properly (NOT FIXED, found 2026-12-29)
Writes over 64 KiB to a new file lose data, on main too. Not part of #2403 (merged). Cause by reading and test results: merged/ntfs-user-buffer-io/STATUS.md.

## ifconfig cannot add an interface again after deleting it (found 2026-12-29 by "Network preferences audit"; NOT CLAIMED, cause not known)
On hrev60072+4281, x86_64 and x86_gcc2h, ipro1000 in QEMU: after `ifconfig --delete /dev/net/ipro1000/0`, the command
`ifconfig /dev/net/ipro1000/0 inet 10.77.0.15 255.255.255.0 up` fails with "Could not add interface: General system error". The device is
still in /dev/net, and restarting net_server brings the interface back. Seen in all 8 rounds, three tries each, always with the Network
application open. Not looked into. Log: merged/network-prefs-names/evidence. RenkuOS issue #1753 describes this, too.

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

## ciss, bce and mps: follow-ups from the reviews (2026-12-31, pr-watch; NOT CLAIMED, no code yet)
#2052 (ciss) and #2053 (bce) merged 2026-12-31. The reviewers' optional points, first three read in our code, the rest as reported:
- ciss: `ciss_flush_adapter()` relies on `ciss_prepare_flush()` having run in `ciss_set_scsi_bus()`. If `alloc_dpc()` fails there, the flush
  at detach sends old buffer contents as the flush flag. Call `ciss_prepare_flush()` first in `ciss_flush_adapter()`, too. mps has no such buffer.
- ciss: main has `register_kernel_shutdown_hook()` now (#1740). The adapter flush at shutdown is only sent when a file system flushes its disk,
  so not with no volume mounted. Use the hook; the comment "Drivers are not told about a shutdown" is out of date.
- mps (#2051, draft): the same hook should call `mps_ir_shutdown()`, which now only runs when the bus goes away, so RAID volumes
  aren't marked clean at a system shutdown. Correct the comment there as well. Do it before the hardware run.
- ciss: an internal command that times out during attach leaves its tag to the next attempt while the adapter still holds the old command.
  mps only releases a request after an answer.
- ciss: one command that is never answered waits forever while other I/O goes on, as in FreeBSD.
- bce: limit resets in a row after a fatal attention, then stop the interface. Look into the dropped frames at full sending speed and
  the one slow copy out (37 MB/s).

## xhci: a jump per transfer limits small transfers (receiving on USB network adapters)
Owner usb-nic since 2026-12-29, branch `xhci-direct-trb`, PR #2589, ready for review since 2026-12-31, submitted/xhci-direct-trb/STATUS.md. Every transfer is a Link TRB on the ring to the
TD's own memory and a Link TRB back, so the controller makes extra fetches over the bus for each one. Laptop, RTL8156B on the
USB-C port (controller behind a Thunderbolt chip), all in one boot, switched while running: jumping 233-329 Mbit/s received by
TCP, directly on the ring 730-862. At fixed rates: 7-8 % of full-size frames missed at 940 Mbit/s against 0-0.1 %. A longer
read queue (60) and a shorter interrupt delay alone made no difference. On USB-A (chipset controller) no clear difference: 791-874 jumping, 765-899 direct,
at most 0.1 % of full-size frames missed either way at fixed rates. So it is the USB-C port behind Thunderbolt that gains.
Done: the real change, VM tests on 64 and 32-bit, a USB-C stick on the laptop (no faster, no harm), the network adapter on the laptop (USB-C 825-865 Mbit/s received instead of 366-499, USB-A no clear difference). Rebased on main after #2393 was merged. Open: reviews.
Evidence: merged/usb-ecm-link-state/evidence/laptop-usb-c-direct.txt and laptop-usb-a-direct.txt

## mkfs: a disk image created again under the same name is not formatted (found 2026-12-30 by bfs-reset; NOT CLAIMED, for later)
`mkfs` leaves the image registered as a file device, and `KDiskDeviceManager::CreateFileDevice()` finds registered files by path only.
When the image is deleted and created again under the same name, mkfs reports success but formats the deleted file. The new image stays
empty and mounting it fails with "Invalid Argument". Seen on hrev60072+4281, x86_gcc2h. Way around it in tests: a new name each time.

## usb_ecm: an unplugged adapter can stay in the interface list, then all networking locks up (found 2026-12-30 by "Network preferences audit"; NOT CLAIMED, no code yet)
Seen on hrev60072+4281 (built 2026-12-25) in QEMU (usb-net on qemu-xhci), with the stock net_server as well as with a changed one, so not caused by
net-server-disabled. In 7 of 145 rounds the log has `/dev/net/usb_ecm/N: link down` right after `device removed`; the other rounds do not have it. After two of the 7 the
interface stayed in the list, and after three others the VM had no network at all (kernel still running, no panic): twice with the changed net_server,
once with the stock one. What followed the last two was not checked. A changed net_server then did 30 of 30 rounds without it. In at least one bad
round a bulk pipe still had a transfer queued (`cancel queued transfers (1)` instead of `(0)`).
Cause not known. Idea to check, by reading only: `ECMDevice::Read()` checks fRemoved and then queues a transfer, which can happen after Removed() has
cancelled the pipe.
**Compared 2026-12-31 (usb-nic), x86_gcc2:** stock went wrong in 14 of 249 rounds where the adapter came up (9 times all networking stopped answering, already
while the adapter was still plugged in; 5 times the interface stayed), #2393 (merged 2026-12-31) in 0 of 209. So #2393 should take care of this; the cause is still not traced.
Separate and on both builds: after about 48 rounds in one boot the adapter no longer comes up (not looked into). merged/usb-ecm-link-state/evidence/unplug-32bit.txt

## AHCI: a 36-byte INQUIRY returns an error (CLAIMED 2026-12-31, owner kernel-slab-disk (alan-be), branch ahci-short-inquiry, PR #2616, ready for review 2026-12-31)
AHCIPort::ScsiInquiry() accepts buffers from 36 bytes on, but always copies its whole 96-byte answer, so a shorter request ends with a data overrun error, and the allocation length of the command is ignored. Reproduced on stock 4859 (x86_64). Buffers below 36 bytes were refused, too. Fix cf829b1949, 2026-12-31: 15 buffer and allocation length pairs right on x86_64 and 32-bit QEMU VMs (main: 6 refused), files and checkfs right, 0 panics. Reviewer agent (opus) on the first version, its two blockers fixed; /code-review high on the final version: nothing in the change. Stress run on x86_64, 10 min: 117,838 requests during file copies and raw reads, none wrong. Not tested on real hardware: no test machine has a disk on an AHCI controller.
Not fixed on main 1c39f8ddef, Haiku a1f50dbbec, air/OS or R5OS; no RenkuOS PR or issue (checked 2026-12-31). Open #2409 touches the driver elsewhere.

## Copyright year 2027 in packages, boot menu, libbe and DriveSetup (CLAIMED 2026-12-31 by "Network preferences audit", PR #2613 ready for review 2026-12-31, branch copyright-2027)
20 files, one line each: 17 package_infos, text_menu.cpp, libbe_version.rdef, DriveSetup.rdef. About this system needs no change: its Haiku line takes the year from the clock, the RenkuOS line says "2026-present" (#1814).
No RenkuOS PR or issue for it (checked 2026-12-31). Source file headers are left alone.

## libposix_error_mapper: a program can hang while it starts (found 2026-12-31, cause proven, PR 2618 open for review)
Owner HP iLO session, branch error-mapper-dlsym-deadlock (Coldfirex fork). Seen as QEMU 8.2.2 hanging at its start on hrev60072+4859, x86_64 (two VM starts; then 1 hang in about
3,700 starts of `qemu-system-x86_64 -machine none -accel tcg`, no NVMM). Stacks of the hung process:
- Main thread: in runtime_loader init_dependencies() (holds the loader's recursive lock), QEMU constructor rcu_init_complete()
  -> rcu_register_thread() -> the static wrapper pthread_mutex_lock() -> __cxa_guard_acquire(), waits for the second thread.
- Second thread (call_rcu_thread): the same wrapper, inside the guarded initialisation, dlsym() -> get_library_symbol(),
  waits for the loader's lock.
Cause: GET_REAL_FUNCTION in src/libs/posix_error_mapper/posix_error_mapper.h is `static ... = dlsym(...)`, which GCC guards
with a lock. A thread started by a constructor and the constructor itself can then wait for each other.
Proof: a small program with the same pattern hung 3 of 3 with a delay that lines the two threads up; with a plain static
pointer without the guard it finished 150 of 150.
Second way to hang (found in review, reproduced 20 of 20 with main on x86_64, x86 and gcc2, in programs and shared libraries): the constructor waits for the thread itself, or for a mutex it holds, while the first wrapper call of that thread waits in dlsym(). Fix 6ea492eee9: all lookups run before the constructors of the program (priority 100, gcc2: section .ctors.65435), unguarded pointer as fallback; all hang tests pass on the three compilers. It is a static library, so programs
such as QEMU need a rebuild to get the fix. haiku/haiku has the macro too, last checked by its commit list (no change since
2026-04-27). GitHub search found no report or PR; A web search of Haiku's bug tracker found nothing. Tested on x86_64 and 32-bit (gcc2 and x86), reviews done, CI passed, ready for review since 2026-12-31. PR 2621 has to be merged first. R5OS and air/OS have the same macro. Other packages using it: not checked.

## runtime_loader: crash when a preloaded add-on calls dlsym() in a constructor (PR 2621 open for review, owner HP iLO session, branch runtime-loader-preload-dlsym)
LD_PRELOAD_ADDONS add-ons are initialized before the program is loaded, so dlsym(RTLD_DEFAULT) passes gProgramImage == NULL to find_undefined_symbol_global(), which reads image->flags. Found by the review of PR 2618, whose early lookups make every preloaded library that contains the error mapper hit it (reproduced on 32-bit, gcc2 and x86: 5 of 5 crash; 0 of 5 with the old mapper, where the library does not call it in a constructor). Fix: a NULL check, 392a081ff5. Tested on x86_64, gcc2 and x86 VMs and on the laptop (stock 5 of 5 crashed, fixed 0 of 5; laptop stress 214,790 starts, none failed); reviews done, CI passed. Has to be merged before PR 2618.
Not fixed on main ecae931f92 or in Haiku; no RenkuOS PR or issue found (checked 2026-12-31). R5OS and air/OS have the same bug. Open PRs 2587 and 2265 touch the loader elsewhere.

## UnitTester: exit status and add-ons that fail to load (PR 2622 open for review, owner Unit Tests session, branch unittester-exit-status)
Reproduced and fixed, see submitted/unittester-exit-status.

## fat_test.sh and extents_test.sh format a fixed disk (PR 2623 open for review, owner Unit Tests session, branch fs-test-scripts-device)
Fixed, see submitted/fs-test-scripts-device. The block size in fat_test.sh is still only printed.

## Found while testing PRs 2622 and 2623 (no owner, no fix started, stock 4281, 2026-12-31)
- fat: files with a name shorter than 8 characters and no extension cannot be executed. support.cpp:1489 on main 1020c69c17 compares 3 bytes with a string of two spaces (cause by reading; the "Permission denied" for a file named fsx was seen on x86_64 and gcc2).
- ext2: e2fsck finds wrong i_blocks counts after extents_test.sh with the real fsx, x86_64 and gcc2. Not checked whether the open ext2 PRs (2342, 2344, 2347, 2394, 2402) cover it.
- HaikuPorts e2fsprogs: mkfs.ext3 does not start, the installed libuuid lacks the versioned uuid_generate. Works with the libuuid of util_linux.
- Shared Kit suite: 3 tests fail on main (x86_64). Support Kit suite: stops in debugger() in ArchivableTest::Instantiate_PlainArchivable_ReturnsNull. Neither compiles with gcc2 (support: DateTimeTest.cpp:83 and 95, UrlTest.cpp:793).

## Network: many long-lived connections at once, torrent-like load (user request, 2026-12-24; CLAIMED 2026-12-31 by "Network Testing - Torrent-like", record: net-torrent-load/README.md)
Our network tests so far are either many short connections (tcpchurn, listenstress,
stress-ng sock/sockmany) or a few fast streams (iperf3), almost all over loopback. A torrent client
instead keeps hundreds of slow two-way connections open for hours on a real NIC, runs UDP (DHT, uTP)
to many peers beside them, waits on all those sockets with poll/select, and writes pieces in random
order into large sparse files (BFS + file cache under network load; see ticket 15585 stalls).
1. Synthetic test first: one program on RenkuOS keeps 300-500 TCP connections to a peer for 1 h+,
   each sending and receiving at a slow, uneven rate, data checked on both ends; a UDP flood to many
   ports beside it; received data written at random offsets into a file on BFS. VMs and laptop,
   x86_64 and 32-bit. Peer: Ubuntu VM 101 (stays off until stress-ng is done or paused).
2. Then a real client (e.g. Transmission from HaikuDepot) downloading a large public Linux ISO on
   the laptop's real NIC; compare the published checksum, run checkfs after.
Before coding: check RenkuOS PRs, Haiku, forks for an existing test.
Checked 2026-12-31: RenkuOS PRs and issues, and the tests on main (3f9a96ad18): no such test. The nearest are
src/tests/system/network/tcp_parallel_upload_test.c and select_test_big.c. Haiku master, air/OS and R5OS searched too: none either.
VM runs passed 2026-12-31 (stock 4281, both architectures, 75 min with loss). Laptop Wi-Fi: found the bug below, passes with its fix. Real client done over USB Ethernet, checksums right.
All results and side findings: net-torrent-load/README.md. Left: reviews of the PR.

### Bug found by it: connect() fails with ENOBUFS when many connections start at once
CLAIMED 2026-12-31 by "Network Testing - Torrent-like", RenkuOS branch tcp-connect-send-queue-full.
PR #2682, open since 2026-12-31: submitted/tcp-connect-send-queue-full/STATUS.md.
Stock 4281, Wi-Fi: 400 connects at once, 30 to 57 fail at once (4 of 4 runs); none with 100 or 50. The card queue holds 50
packets; TCPEndpoint::Connect() closes the connection when the first SYN cannot be queued instead of letting the retransmit
timer send it. Same code in Haiku and air/OS. RenkuOS #124 (rainygirl) proposed the same change; closed by its author the
same day, no comments. Fix: src/add-ons/kernel/network/protocols/tcp/TCPEndpoint.cpp only.

## Pulse: empty CPU bars and audit fixes (user request, 2026-12-31)
Owner pulse-audit (session "Audit - Pulse"), RenkuOS branch pulse-audit-fixes, PR #2666. Scope: bars stay empty below 5 % load;
--deskbar does not add the Deskbar item; Deskbar mode leaves the window open and reopens it later; "About" from the
Deskbar item also opens the main window; processor picture cut off with 2 CPUs; Deskbar item overwrites newer settings;
unset values when settings or CPU data cannot be read.
Not in scope: window flags (#1770), scaling (#1242, draft, same files).
Checked and not a bug: settings window use after free on quit (the app waits for the window's lock first).
Tested before/after on x86_64 and x86_gcc2h (final version), the laptop and VirtualBox (first version) 2026-12-31.
Two reviews found that starting Pulse did nothing while only About or the settings of the item were open, and that a
running Pulse overwrote the mode chosen in the item; both reproduced and fixed. CI passed, ready for review since 2026-12-31.

## Time preferences: clock set wrong by Revert, Feb 29 and the minute hand (user request, 2026-12-31)
CLAIMED 2026-12-31 by "Audit - Time Preferences", RenkuOS branch time-prefs-clock-fixes (first of three small PRs).
PR #2667, ready for review since 2026-12-31: submitted/time-prefs-clock-fixes/STATUS.md.
Reproduced on stock hrev60072+4859, x86_64: Revert after a GMT/local or zone change leaves the clock off by the zone
offset (or the difference of the two), and Revert of anything resets the clock to launch time + uptime. Also on 32-bit:
changing the year on Feb 29 sets 1970, dragging the minute hand to just left of 12 adds an hour (23:30 becomes 00:00 of
the same day). Files: src/preferences/time (BaseView, DateTimeView, TimeWindow, AnalogClock), shared DateTimeEdit.cpp.
CLAIMED 2026-12-31, same owner, second PR: the Time zone tab (selection jumps back in GMT mode, Revert button, hidden times), branch time-zone-tab-fixes, file src/preferences/time/ZoneView.*.
PR #2671 (ready for review since 2026-12-31, merge #2667 first): submitted/time-zone-tab-fixes/STATUS.md.
CLAIMED 2026-12-31, same owner, third PR: the Network time tab, branch network-time-tab-fixes, files src/preferences/time/NetworkTimeView.* and a few lines in ntp.cpp. Scope: Revert before a settings file exists empties the list; removing the last server leaves no default; Stop kills the thread and leaks its socket; the thread reads the settings while they can change; old error text on a timeout; fraction of a second lost on 32-bit.
Not in scope: IPv4 lookup and the exit code of Time --update (both in #2611).
PR #2684 (ready for review since 2026-12-31): submitted/network-time-tab-fixes/STATUS.md.

## BFS attributes: truncating doesn't update everything (left over from #2527, NOT CLAIMED)
Left over, by reading only, not claimed (all in main as well): O_TRUNC does nothing for an attribute in the inode, so old data stays if the first write is not at position 0; an attribute with its own file and an index keeps its old index key when it is opened with O_TRUNC and replaced; writes at a position other than 0 never update the index. The three belong together: truncating properly also has to update the index.

## ext2: a split transaction may log changes of the next entry (left over from #2543, NOT CLAIMED)
By reading: `_WritePartialTransactionToLog()` has the pattern that #2543 fixed in BFS. R5OS changed it in f02d74ba27. See merged/bfs-split-log-contents.

## PCIe hotplug: devices added while running (user request, 2026-12-29)
CLAIMED 2026-12-31 by "PCIe HotPlug Support", branch pci-hotplug. ALSO CLAIMED 2026-12-31: removing a USB host controller that left the bus (bus_managers/usb Stack.cpp, BusManager.cpp, usb.cpp, usb_private.h and busses/usb/xhci.cpp); pulling one panics in Object::~Object() today. Draft PR: RenkuOS #2699. Files: bus_managers/pci (new pci_hotplug.cpp, pci.cpp, pci.h,
pci_root.cpp, pci_module.cpp), headers/private/drivers/pci_hotplug.h, libs/compat/freebsd_network (device.c, device_hooks.c,
driver.c, if.c), device_manager (devfs.cpp, legacy_drivers.cpp). Searched again 2026-12-31: no RenkuOS PR or issue, nothing found
in Haiku or R5OS; air/OS has no newer hot-plug commits than the four below. #2410 (open) changes pci.cpp and pci.h too.
PCI devices are only found at boot. The pci bus manager knows the hot-plug capability by name, but
nothing in it adds or removes a device later.
- Seen on a Dell XPS 15 9560: the USB-C port sits behind a Thunderbolt chip (bridges 8086:1576, USB
  controller 8086:15b5, under root port 0:29.6). The chip is only on the PCI bus if something is
  plugged into the port when the laptop starts. An adapter plugged in later is not noticed at all.
- Not looked at: how the chip shows up (PCIe slot interrupts or ACPI notifications), and what is
  needed for bus numbers, bridge windows, driver attach and removal. The firmware already leaves bus
  numbers 6 to 62 and memory windows for this port.
- Related, merged: #1043 (xhci with a controller that left the bus), #1013 and #1021 (bridge bus
  numbers and windows).
- Plan (user decision 2026-12-30: port the PCI and network parts from air/OS, leave its USB4
  driver out). air/OS is airos-works/haiku, author jmgasper, MIT license:
  - e029b90633 (2026-11-04): only the pci bus manager parts and headers/private/drivers/pci_hotplug.h.
    The rest of that commit is the USB4 driver.
  - c12e6f6975 (2026-11-04): only pci_hotplug.cpp (prefetchable bridge windows kept apart).
  - e6cc474e67 (2026-12-16): a thread that watches the hot-plug ports, for machines where the firmware
    runs Thunderbolt; freebsd_network lets removed cards go and attaches new ones; devfs/legacy_drivers.
  - 3bebb2cb08 (2026-12-17): bridge windows are given back after a removal, faster return of a card.
  Tested by its author with an e1000e in QEMU (q35) and a ThinkPad X12 with a Thunderbolt dock.
- Searched 2026-12-30: nobody works on this in RenkuOS (PRs, issues, main) or, as far as found, in Haiku
  (open: ticket #12889, unfinished change 6773 from 2023). R5OS only uses the window code at boot (its
  PR #5276). Search again before starting.
- First steps: (1) does the root port 0:29.6 of the Dell report a hot-plug capable slot? The air/OS code
  ignores ports that don't. Read only. (2) Compare the air/OS pci.cpp/pci.h with main: ours has its own
  suspend code (a65167ed43) and bridge repairs (#1013, #1021). main has no devfs_probe_new_hardware().
  (3) QEMU q35: plug and pull an e1000e, x86_64 and x86_gcc2h, then the Dell.
- Not covered by the port as far as known: pulling NVMe drives or graphics cards. Needs its own tests.
- Open PRs in the same files: #2410 (pci.cpp, pci.h), #2260 (devfs.cpp), #2053 (freebsd_network
  device.c), #1553 (device_hooks.c).
- Ported commits keep their author and need the Ported-from + Ported-from-license trailers.
- RESULTS 2027-01-01, local head d0f1ab973a (draft PR #2699 had the first 7 of 12 commits then):
  - Dell XPS 15 9560, USB-C port 0:29.6 with a USB LAN adapter, link switched off and on by software: 11 of 11 rounds,
    controller and adapter gone after 1 s, back after 2 s; IPv4 address about 30 s later, as at boot. Stock 4281, same
    test once: the controller left and did not come back in 20 s. NOT TESTED: a real plug into the empty port after boot.
  - QEMU q35, 64-bit and 32-bit (gcc2h): e1000e plug and pull 3 of 3; xHCI controller with keyboard and tablet pulled
    20 of 20, on both. Known limits: only xHCI controllers can be removed; cards without MSI get no interrupt line.
  - Pulling the controller of a mounted BFS disk that is being written: first 4 rounds fine on 32-bit, then "acquire_spinlock ...
    deadbeef" in IOSchedulerSimple::_RequestNotifier(); 64-bit in round 1. Same signature as in open PR #1916 (DruSatori). To be
    repeated with #1916 added (test build only).
  - Stock, 32-bit, only the USB disk pulled 4 times while written: "could not write back" without end (see #1448) and
    the shutdown hangs. So that part is not from this branch.
- SECOND CAUSE on the Dell, 2027-01-01: about one second after a plug event the firmware numbers the buses and sets the windows of the
  Thunderbolt bridges itself (software SMI, then ACPI Notify(RP15, 0) "look now"). Our scan starts when the link is up, which is earlier, so the
  controller moved from bus 0a to 3e under the driver: "controller is gone", no adapter.
  Fix in local commit d9c92a48dc, NOT in PR #2699 yet, in review: wait until the bridges' numbers and windows were quiet for 300 ms, and start over
  if the firmware changes them later. Link switched off and on by software: 5 of 5 (without the commit, rounds 4 and 5 failed). Once the
  firmware changed them again about 5 s later, and the port came back by itself. NOT TESTED: replugs by hand, and the VM tests with this commit.
  The Dell also needs #2784 for replugs.
- RESULTS 2027-01-01, later, local head 2a719e18a3 (14 commits, 7 of them not pushed yet). New since d0f1ab973a: XHCI::Start() gives up
  when the controller leaves while it is started (review finding; registers then read as all ones), and 100 ms wait after the
  link is up before the first access (PCIe 6.6.1).
  - Start test, QEMU, NEC xHCI, registers forced to all ones from one of 4 points (test build). Without the fix, 32-bit: points 1
    and 2 page fault in XHCI::Start, point 3 panic in the destructor; 64-bit: points 1 and 2 page faults. Points not listed were
    not run. With the fix: 10 of 10 starts fine on both (2 normal, 8 with the controller gone).
  - 32-bit, head: e1000e 3 rounds, xHCI with keyboard and tablet 20 of 20. 64-bit, head: see the final results below.
  - 32-bit, head + #1916, USB controller pulled with a disk: raw writes 10 of 10, idle mounted BFS 10 of 10, FAT being written
    10 of 10, no panic. BFS being WRITTEN, 64-bit: #1916's panic is gone, but round 1 ends in "last transaction (2) still open!"
    (cache_start_transaction <- Journal::Lock <- bfs_write), the known BFS bug of #1855/#1962. Both conflict with main, not tried.
  - 32-bit: port without a power controller 3 of 3; cards with a 256 MB and a 4 GB BAR are refused ("cannot be used, it has no
    address space"), a normal card works afterwards; tunnel interface deleted and added again under tcpdump 20 of 20.
  - The deliberate crash on the build without the fix left G6VM 11's QEMU aborted and held by debug_server (NVMM "Unexpected VM exit").
- RESULTS 2027-01-01, final head 7f028623bf (19 commits, all in draft PR #2699). New: each port has its own retry time; a freed range is merged
  with the one above it (FreeResource(), also wrong on main); a second layout with smaller bridge windows if a device gets no address.
  - QEMU q35, 64-bit and 32-bit, same results on both: plug, ping, pull 3 of 3; port without a power controller 3 of 3; card pulled under
    traffic 20 of 20; xHCI with keyboard and tablet 20 of 20; bridge with devices behind it 3 of 3; too large card refused, normal card works after.
  - Bridge forced to 32-bit windows, with a 64 MB card or an 8 GB and a 1 MB card: before, no device behind it works; after, network card and
    USB controller work (3 of 3). Four bridges that fill the port: no bridge keeps an address of the layout that was dropped (3 of 3).
  - Broken device in another port: a new card is found in about 1 s or less, before 14 to 38 s.
  - Earlier states, both systems: start test 10 of 10; with #1916: raw, FAT and idle BFS disk pulled 10 of 10. In one later 64-bit raw run
    QEMU itself crashed in its emulated xHCI after 6 good rounds; not finished.
  - Reviews: renkuos-code-reviewer with re-reviews of each change, last one without findings; /code-review once (12 findings, dealt with).
  - Known limits: see the PR. Windows are aligned to powers of two; a device too large for the port can still keep others behind its bridge out.
  - OPEN: plugging into the empty USB-C port of the Dell by hand; PR size (label or split).
  - OPEN, 2027-01-01, Dell, final state 7f028623bf: 5 software link off and on rounds. 1 to 3 good; in 4 and 5 the PCI devices came
    back and the xHCI controller started, but "failed to enable slot: Operation timed out", adapter gone. An earlier state passed
    11 of 11 with the same script and timing, so a regression is not ruled out. RETESTED 2027-01-01 with clean
    restarts: build 29 (final + logging) failed in round 10 of 15 and in round 3, the earlier state in round 1, all with the same error,
    so the later commits did not cause it. Once it fails, every later round fails until a restart (a warm one is enough). AER of the
    controller: malformed TLP first, then completion timeout, on the reply to its first read after the start (16 bytes). Did not help:
    clearing AER, D3hot and back. Bridge windows and DMA addresses are right. Suspected, not shown: the software link switch leaves
    the controller powered, a real unplug should not. To be decided by a hands-on unplug test. Cause not known. Read live before:
    controller running, no error in USBSTS, command ring active, bus master on, PCIe device status 0x14 (fatal error detected; not
    yet compared with a good round). Not it: lost interrupts (the forced look at the event ring found nothing), packet sizes
    (whole chain at 128). The laptop then panicked because state was read with dd from /dev/misc/mem: a separate
    bug in the mem driver, not in the hotplug code (see "mem driver: reading /dev/misc/mem panics").
  - OPEN, by reading only: nothing sets the maximum payload size of a hot plugged device. Behind a port that the firmware set to
    256 bytes, a device that starts at 128 could reject replies. Check the spec and Linux pci_configure_mps(), then decide.
- RESULTS 2027-01-01 evening, final head f0ca570857 (21 commits, all in draft PR #2699). New: a changed bridge setup is started over three times at once,
  then after 5 s up to a minute; the addresses of a pulled device stay taken while its driver still uses them; drivers without detach.
  - Dell, unplugged and plugged in by hand, 3 slow and 3 quick rounds: the adapter was found every time and worked at the end. In the quick
    ones it dropped out and came back a few times, up to 12 s. An address takes about 33 s after link up, also after a plain restart; cause not looked at.
  - Dell, link switched by software 70 times on the final state: the controller answered every time. The "failed to enable slot" state of
    the earlier builds (7 boots) was not seen again. CAUSE STILL NOT KNOWN; never seen after a real unplug.
  - QEMU q35: full set on 64-bit and 32-bit without a panic. Sound card pull passes in both widths (one round
    each), two cards pulled while in use 5 of 5 (64-bit, build 47). Pings right after a plug-in are lost in 5 of 40 rounds (64-bit).
  - OLD BUG, not from this branch, not worked on, no owner: a TCP connection that is still open when an interface goes down or is
    removed keeps its route (TCPEndpoint fRoute, taken once in _PrepareSendPath) and keeps sending through the old interface. That makes
    an ARP entry for the gateway, which fails after 5 s and is then rejected for 20 s (ARP_REJECT_TIMEOUT). The ARP cache is shared by all
    interfaces, so the new interface gets "No route to host" until that runs out. Steps: second card, open `nc` to its gateway that
    sends a line every 2 s, `ifconfig <card> down`, 16 s, `ifconfig <card> auto-config up`, ping. Stock hrev60072+4281, 64 and 32-bit:
    the first 13 pings are lost in 2 of 2 rounds each, 0 of 2 without the connection. The route and ARP parts are by reading.
    No PR or issue found for it in RenkuOS by a title search; search again before a fix.
  - PR rebased on main 3209f74722 (one small conflict with #1522 in usb BusManager.cpp), pushed 2027-01-02 as 4cdbe13fee.
    Test build 52 (with #2784 added), 64 and 32-bit in QEMU: card 3/3, USB controller 10/10, card in use 10/10 pulls, pulled NVMe disk 2/2, no panic.
    Pings after a plug-in lost in 1 of 10 (64-bit) and 2 of 10 rounds (32-bit), the known lost-ping case.
  - Seen once on the Dell, test build 39: iaxwifi200 logged "fatal firmware error". Not looked at; #2594 touches that driver.
  - On stock, after a restart with the adapter plugged in, its controller was missing once and there after the next restart. Seen once, cause not known.
  - LIMIT, also on main: usb_ecm takes a number with create_id() for each interface and never frees it, and a name has only 64 of them
    (device_manager/id_generator.cpp). After 64 plug-ins in one boot the adapter gets no interface. Other drivers create ids
    without a free call in the same file (usb_disk, nvme_disk, virtio_net and more; by grep only). Not worked on.
  - REAL, separate, not worked on: net_server keeps one thread for each removed interface (about 64 after 64 removals), and still sends
    DHCP requests for removed ones. Seen on the Dell on the test build, not checked on stock.
  - Possible follow-up, not started: drivers for hot-added NVMe, SATA and sound devices. Today they get one at the next boot.
- net_server and removed interfaces: NOT A BUG as first noted here. Tested on 32-bit, 3 pulls each: the name servers of a pulled card
  leave resolv.conf with and without the change, so branch net-server-removed-interface is dropped (local only, no PR).
  REAL, separate, not worked on: after "ifconfig --delete <interface>" with the card still there, its name servers stay in
  resolv.conf (stock net_server too).

- Hands-on test on the Dell 2027-01-01 (build 29, USB-C network adapter): pulling it out is handled cleanly. Plugging it back in found nothing. The cause is a
  separate bug, "ACPI: events signalled while the kernel starts are lost" below. With the lost signal replaced by hand, the same replug worked without a restart.
- For the QEMU crash of G6VM 1 (note of 45bf991d). Commands of one round of that test, by the script: `device_add nec-usb-xhci,id=x1,bus=rp2,msi=on,msix=off`, 5 s,
  usb-kbd and usb-tablet added to it, 4 s, `device_del x1`, then at once (next ssh command) the test program in the guest turns the slot's power off (slot 0:4.0).

## ActivityMonitor: audit fixes (user request, 2026-12-31)
Owner activity-monitor-audit ("Audit - Activity Monitor"), RenkuOS branches activitymonitor-*.
PRs #2705 to #2709, open since 2027-01-01: submitted/activitymonitor-audit-fixes/STATUS.md.
Scope, all in src/apps/activitymonitor: graph lists out of step after removing a graph, leaks (views, CircularBuffer,
right-click menu), network and page fault rates when a counter drops, settings window and always on top, zoom overflow,
graph order with many CPUs, empty value range, CPU speed label and scale, media node count, failed sensor shown as 0,
settings file erased before it is rebuilt, graph colors saved under translated names, debug output.
Checked before coding: RenkuOS PRs and issues: none fix these (open #1242/#1245 change other lines of ActivityWindow.cpp).
Haiku and air/OS: none. R5OS has two of them in its own changed copy (c1e5103671, 2026-12-13): the view
history removed together with its graph, and the empty value range. Own fixes, R5OS credited (user decision).


## mem driver: reading /dev/misc/mem panics with a SMAP violation (found 2027-01-01, user request: fix it)
CLAIMED 2027-01-02 by "PCIe HotPlug Support", branch mem-driver-smap. File: drivers/misc/mem.c (the two protection flags only).
Check for known fixes repeated 2027-01-02: none in RenkuOS PRs or issues. Reproduced on stock hrev60072+4281, x86_64, VM with --cpu host: dd bs=16 from 0xf0000 panics in mem_copy(). 32-bit does not panic, its kernel never turns SMAP on.
FIX: PR #2835 (bfd9d99695), open since 2027-01-02. Tested in QEMU on 64 and 32-bit (read and write) and on the Dell XPS 15 9560. Reviewed.
Other drivers with userland flags on map_physical_memory(), NOT CHECKED whether they can panic: 53c8xx, buslogic, etherpci, several graphics drivers.
Seen once on the Dell laptop (SMAP on), dd as root with bs=16: "SMAP violation user-mapped address ... touched from kernel",
mem_copy() <- mem_read() <- common_user_io(). Not caused by the hotplug branch, which does not touch this driver.
Cause, by reading: mem_read() and mem_write() (src/add-ons/kernel/drivers/misc/mem.c) map the physical memory with B_READ_AREA and
B_WRITE_AREA, so its pages are user accessible, and mem_copy() then touches them directly from the kernel. Root only.
Regression from 98ae49f34d (#573), which added the direct accesses. Haiku master and air/OS have the same mapping calls, but still copy with
user_memcpy() only, so they do not panic. No RenkuOS issue or PR found for "dev/misc/mem", "mem_copy", "SMAP violation".
To do: wait for the PR; check the other drivers listed above.


## ACPI: events signalled while the kernel starts are lost (found 2027-01-01)
CLAIMED 2027-01-01 by "PCIe HotPlug Support", branch acpi-early-signal. File: bus_managers/acpi/ACPICAHaiku.cpp (semaphore functions)
and acpica/include/platform/achaiku.h. Own PR, separate from #2699; the USB-C replug on the Dell laptop needs both.
Cause: release_sem_etc() returns B_OK without doing anything while gKernelStartup is set. The ACPI bus manager runs the firmware's
_INI methods in that phase, so an AML Signal() there is lost, and a later Wait(event, 0xFFFF) never ends.
Effect on the Dell XPS 15 9560: \_SB.PCI0._INI signals WFEV once. The first Thunderbolt plug event (GPE 0x42, XTBT) waits for WFEV
for ever on acpi_task. The firmware then never sets up the USB-C controller, and every later ACPI event is stuck behind it.
Proof: acpi_task was waiting on the event's semaphore with two jobs queued. Releasing that semaphore once, with a throwaway test driver,
ran both jobs, and the adapter that had not come back after a replug was found within 10 seconds, without a restart.
Checked before coding: same code in RenkuOS main, Haiku master and air/OS. Nothing found in RenkuOS PRs or issues.
- R5OS has the same code too. Fix written 2027-01-01 (one file, 75 lines; sem.cpp is not changed): units signalled while gKernelStartup is set
  are queued and released before the first wait after the startup.
- Reproduced in a VM on stock 4281, no laptop needed: an extra SSDT (QEMU `-acpitable file=evt.aml`) signals events in an _INI method, and
  `acpi_call` then counts the units that arrived. One early signal counts as 0, three count as 0. The control, signalled after boot, is right.
- 2027-01-01: draft PR #2784 (e7ef91c619). In a VM on 64-bit and 32-bit (gcc2h): one early signal arrives as 0 on stock 4281 and on main, as 1
  with the fix; three arrive as 0, 0 and 3; signals after the startup arrive on all. On the Dell, acpi_task is idle again after every plug
  event. Review and final code review: nothing open. To do: replugs by hand on the Dell, then mark ready.

## QEMU 8.2.2 on NVMM: two crashes on the HP server (HP iLO (alan-be), claimed 2027-01-01, user request)
Both seen once, 2027-01-01, during PCIe hot plug tests. The first is reproduced, the second is from the crash report and by reading.
- 32-bit guest, abort() in nvmm_vcpu_exec() after "Unexpected VM exit code 0xffffffffffffffff [hw=0x9]": exit 9 is a task
  switch. The 32-bit kernel handles a double fault through a task gate (set_task_gate(), 32/descriptors.cpp), Intel CPUs
  always exit on a task switch, and nvmm_x86_vmx.c has no case for it, so it returns NVMM_VCPU_EXIT_INVALID and QEMU aborts.
  A double fault in a 32-bit guest thus ends QEMU instead of entering KDL.
  REPRODUCED 2027-01-01 with a small driver that forces a double fault: 32-bit guest, same message and abort. Control, same driver in a
  64-bit guest (no task gate there): KDL comes up and QEMU keeps running. NetBSD trunk, DragonFlyBSD master and QEMU master
  don't handle it either, so a newer QEMU alone does not help. No open RenkuOS PR or issue covers it.
  Options: small, report the task switch as a shutdown (guest restarts, crash information lost); full, emulate the task switch so the
  guest reaches KDL. Chosen: full. CLAIMED by HP iLO (alan-be) 2027-01-01, branch nvmm-task-switch, PR #2796 (ready for review 2027-01-01, reviews done, checks green): nvmm_x86_vmx.c
  reports the task switch as a new exit, libnvmm carries it out inside nvmm_vcpu_run(), QEMU needs no change.
  TESTED 2027-01-01 in VM 110 (nested VMX, stock 4281 + driver and library of the branch): unit test 36 of 36 cases, 200 runs; double fault in a
  32-bit guest enters KDL and QEMU goes on (old build: QEMU aborts); 64-bit guest boots and copies files.
  TESTED 2027-01-01 on the laptop, no hypervisor below (i7-7700HQ, stock 4281 + the same driver and library), 1 CPU: unit test 51 of 51 runs, 32-bit double
  fault enters KDL (right CR3 set first, otherwise the guest restarts, see #2797), 64-bit guest boots, compiles and shuts down cleanly. Host fine, stock restored.
  Agent review done, findings worked in. The unit test is in the branch nvmm-task-switch-test, own PR later (size limit).
- 64-bit guest, jump to address 0 below xhci_pci_intr_raise(): the registers match msi_send_message() calling
  dev->msi_trigger, which pci_qdev_unrealize() sets to NULL. Likely a guest write to the controller that was waiting for
  QEMU's main lock while the controller was unplugged. QEMU master still has the same code path.
- Crash 2 (USB controller unplugged, 64-bit guest): reproduced 2027-01-01 on the server, host and guest hrev60072+4859, 2 of 2
  tries; the crash is the same call as in the first report (xhci_pci_intr_raise() + 0xb7 calls address 0). The control run, same
  load without the unplug, kept running. Stock guest: the controller (nec-usb-xhci, MSI) sits behind a PCIe port from the start,
  a test program keeps its interrupt busy from three threads and switches the slot's power off.
  Not a fault of RenkuOS's hot plug code or NVMM, by reading: one virtual CPU looks the device's registers up, then waits for QEMU's
  main lock while another one removes the device. It gets the lock afterwards and still writes to the removed device, whose MSI
  function is already NULL. QEMU 11.2.0 has the same code in all places involved, so the update alone should not fix it
  (not tested). A web search found no existing fix.
  Possible small fix for the port: ignore register accesses once the device is no longer realized. Not written.
  The same test was run on 11.2.0 on 2027-01-02; the results are kept in private notes.
- Probably crash 2 again, on a second host: 2027-01-01 16:33, VM 110 on the Proxmox host (QEMU 11.1.3, KVM, 32-bit guest): QEMU segfault, jump to address 0, while
  the test unplugged a bridge with a busy nec-usb-xhci (MSI) behind it. No core file, so the same call is not proven. No panic in the guest log.
  If it is the same, neither NVMM nor QEMU 8.2.2 is needed for it. (pci-hotplug)

## 32-bit kernel: a double fault with PAE does not enter KDL (found 2027-01-01 by HP iLO (alan-be), CLAIMED 2027-01-01 by HP iLO (alan-be), branch double-fault-pae)
init_double_fault() (x86/32/descriptors.cpp) stores the CR3 of the boot loader in the double fault TSS. Later _EnablePAE()
(X86PagingMethodPAE.cpp) turns PAE on and changes CR3, but not the TSS. The old page directory holds no valid PAE entries, so the task switch fails.
PROVEN on stock hrev60072+4281, 2 CPUs: directly under KVM the CPU hangs on the faulting instruction (no KDL); under NVMM with #2796 the guest restarts.
Control, same double fault after setting the TSS's CR3 to the current one: KDL comes up in both. On real hardware not tested, a restart is likely.
Fix: PR #2797, ready for review since 2027-01-02 (head 4f4727ca8a) sets the CR3 of each CPU's double fault TSS in _EnablePAE(). Reviewed. VM test 2027-01-02 passed: KDL on CPU 0 and 1 with PAE and on CPU 1 without PAE, the old kernel hangs. Final code review clean. Upstream Haiku has the same code. No RenkuOS PR or issue found.

## virtio: panic at boot when a queue has size 0 (found 2027-01-02 by HP iLO (alan-be), NOT CLAIMED)
PROVEN on 32-bit hrev60072+4281 under KVM, virtio graphics card, kernel setting 4gb_memory_limit (no PAE): page fault at 0xccccccf4 in VirtioQueue::~VirtioQueue(),
called by VirtioDevice::AllocateQueues() from virtio_gpu_init_device(). Same panic with two kernels, standard VGA boots fine. With PAE the same card works.
By reading, also in main (3209f74722): if get_queue_ring_size() returns 0 or a bad size, AllocateQueues() calls _DestroyQueues(index + 1), which deletes fQueues[index], never set.
~VirtioQueue() also deletes fDescriptors entries that were never set if the constructor stopped early. Why the card reports size 0 without PAE is not known yet.
Possible fix: clear the array after allocating it, and give the members safe start values. Related open PR: #2584 (virtio_gpu, different code).

## Kernel debugger: "reboot" did nothing on the Dell laptop (seen once 2027-01-01, CLAIMED 2027-01-02 by PCIe HotPlug Support (alan-be), branch kdl-reboot)
After the /dev/misc/mem panic the KDL command "reboot" was accepted but the machine stayed on, and it had to be power-cycled.
Seen on a hot plug test build. Not checked on stock, cause not known.
By reading, main 3209f74722: inside KDL, acpi_shutdown() returns at once, so arch_cpu_shutdown() only tries the keyboard controller (0xfe to port
0x64) and then a triple fault. ACPI reset register and port 0xcf9 are never tried there. Haiku does the same. No RenkuOS PR or issue found.
Idea, not tested: also try the ACPI reset register and 0xcf9 before the triple fault. A laptop test needs somebody at its keyboard.
Plan: read the reset register from the ACPI FADT table at boot, keep it, and write to it in arch_cpu_shutdown() after the keyboard controller and
before the triple fault. Only a register in I/O space, so nothing is mapped or allocated in the debugger. Main, Haiku and air/OS all lack this (2027-01-02).
air/OS notes that a 0xcf9 reset clears the saved syslog on a 2017 iMac, so the keyboard controller stays first.
PR #2838 (reboot by itself after 60 s in KDL, by ltouati) calls arch_cpu_shutdown() and does not change it: no overlap, and it needs this to work.

## generic/dpc: work queued while the kernel starts stays behind (left over from acpi-early-signal, NOT CLAIMED)
By reading, in main: queue_dpc() stores the item, but its release_sem_etc() does nothing while gKernelStartup is set. dpc_thread() runs one item
per unit, so that item waits until another one is queued, and the queue stays one item behind for good. Only path found so far: EC queries during
ACPI initialisation (EmbeddedController.cpp, after 16 in a row), which is rare. Possible fix: run items while count > 0, also once at thread start.
