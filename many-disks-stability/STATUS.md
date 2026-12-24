# many-disks-stability (TODO "Stability with many disks attached", user request 2026-12-15)

Owner: nvmm-audit (alan-be) since 2026-12-19 (handed over by the PR watcher session 47b9bf, owner until then). Phase 1 done on VM 109 (32-bit) 2026-12-18; x86_64 and the later phases not yet.

## Phase 1, VM 109 (x86_gcc2, stock hrev60072+2732), 2026-12-18
Setup: 10 extra 3 GiB disks on Storage (zfs, same host disk): sata1-5 (AHCI), virtio0-3 (virtio-blk), scsi0
(virtio-scsi). Own snapshot md-claude; rolled back, deleted, volumes freed afterwards.
- Detection: virtio-blk disks are never found on 32-bit: virtio_block is packaged only for x86_64, arm, arm64,
  riscv64 (build/jam/packages/Haiku:153). Feature gap, not a crash. The other 6 were found on all 10 cold boots, no
  panic (phase1-109/md109-boots.txt). Boot to ssh 13-14 s with 10 extra disks; a single baseline boot without them took
  19 s (first boot after a snapshot, not comparable).
- Load (load.sh): BFS on all 6, on each stress-ng --filerace 2 --hdd 1 --hdd-bytes 256M -t 300 plus a cp loop of
  20 MB files with md5 checks, until the disks are full.
  Run 1 found a scsi_periph bug: my size check read past the end of the virtio-scsi disk, after which every
  transfer past 1 GiB failed until reboot (BFS: mkdir "General system error", unmount hung). Fix: hf
  submitted/scsi-periph-rw10-opcode-only/ (RenkuOS/Source#1616).
  Run 2 (with that fix installed): when the disks were full the system stopped making progress and stayed so for
  30+ min: 37 stress-ng processes alive, free blocks unchanged over 60 s, cp stuck in wait on md1 (virtio-scsi) and
  md5 (AHCI), ~78 "vnode N is busy!" syslog lines per second. ps -a (phase1-109/ps-a-hang.txt): the page writers of
  5 of 6 test disks had ~315 s kernel time each, the one of the least full disk 15 s. Boot volume still writable.
  Matches the page writer busy loop fixed by #1593 (page-writer-unwritable-rest, perf-scaling). KDL entered with qm
  sendkey, but VM 109 has no serial port and the screen does not show KDL, so no stacks.
  perf-scaling will rerun load.sh with their 32-bit "base" kernel (main + #1593 + notifier fix +
  page-writer-failed-writes) at the end of their VM 109 slot, with a serial port for stacks.

## Next
- Rerun with #1593 and #1511 (perf-scaling, next VM 109 slot).
- x86_64 on VM 108 (virtio-blk available there), USB and NVMe disks, mixed file systems, a slow disk, mount/unmount
  loop, low memory: the rest of the TODO list.

## Phase 1 rerun with page writer fixes, VM 109, 2026-12-18 (run by perf-scaling)
Kernel kernel_x86 63e4d85d = main + #1593 (page-writer-unwritable-rest) + the vnode notifier fix (put_vnode_async) +
page-writer-failed-writes (a0afcc4aa6), package 2732-9412, md5-checked in place. Same load.sh, T=300, same 6 disks
(sata1-5 + scsi0 3 GiB). Files: phase1-109-pw/.
- The stress phases finished; no writer or page writer hang this time (stock hung there, see above). Still 380827
  "vnode N is busy!" lines in the serial log.
- The final checkfs -c on the first volume panicked, twice after "co": ASSERT FAILED vfs.cpp:1110 oldRefCount > 0 in
  dec_vnode_ref_count <- put_vnode <- FileSystemVisitor::Next <- bfs_ioctl (BFSPartitionHandle::Repair, check only),
  right after "Could not open inode at 873519: Device/File/Resource busy" (phase1-109-pw/serial-panic-excerpt.txt).
  That is the bug #1511 fixes (the checkfs walker puts a node whose get_vnode failed); this kernel did not have #1511.
- No checkfs counters as a result. Next: rerun with #1511 added (perf-scaling offered their next VM 109 slot).

## Phase 2, VM 108 (x86_64, stock hrev60072+2732), 2026-12-18
Setup: 9 extra 2 GiB disks on local-lvm: sata1-3 (AHCI), virtio0-3 (virtio-blk), scsi0-1 (virtio-scsi), plus the
existing sata0 and the nvme-test disk. Own snapshot md-claude. Files: phase2-108/.
- Detection: 8 of 9 found on every boot that came up. virtio-blk works on x86_64 (all 4 found). Missing: scsi1, the
  virtio-scsi disk at LUN 1: the bug #1613 fixes.
- Boots: 36 cold boots, 4 hangs (boots 3 and 8 of the first 10, boot 11 of the next 20, boot 6 of the last 6);
  the rest 18-19 s to ssh, no panic. A hang: blue desktop, Tracker and Deskbar started, no network (no ping).
- Cause, from the kernel debugger over a serial log (phase2-108/hang-kdl-*.txt): the network stack deadlock that #1529
  (net-interface-lock-deadlock, approved, not merged) fixes. "/dev/net/virtio/0 consumer" (194) holds the device
  receive lock and waits for the interface lock in Interface::AddressForDestination() (ipv4_receive_data ->
  datalink_is_local_address); DHCPv6 (200) holds the interface lock in CreateDomainDatalinkIfNeeded() and waits for
  the receive lock in register_device_handler() (ipv6_datalink_init). net_server, SLAAC and launch_daemon wait behind
  them. Not caused by the disks; about 1 boot in 10 here, more often than seen before (more boot-time work, so the
  window is hit more often).
- Load (phase2-108/load.sh, T=300, 8 disks: virtio-scsi LUN 0, AHCI x3, virtio-blk x4; stops itself before a disk is
  full): the stress phase ran through and the script reached its final checkfs, which panicked: ASSERT FAILED
  vfs.cpp:1072 oldRefCount > 0 in put_vnode <- FileSystemVisitor::Next <- bfs_ioctl (BFSPartitionHandle::Repair),
  the bug #1511 fixes, now also seen on x86_64 stock. Just before it: "fs_unmount(): inode 524304 is busy".
  Serial log counts (phase2-108/load-serial-counts.txt): 274104 "vnode N is busy!" lines, and 1701
  "bfs: Could not find value in index size/last_modified" lines, starting early in the load. There was no crash before
  them, so this is not #1614's case (stale entry after a crash); hf ties the message under filerace to the race #1502
  covers (vfs-notifier-vnode-free/STATUS.md). Not shown to be either without a build with the fix. No writer hang this
  time (the disks never filled).
- The load output (~/md/load.out on /boot, created about 7 min before the panic) was gone after the hard reset; the
  script itself (written a minute earlier) was there. Passed to bfs-reset as a data point, not analysed.
- Per-volume results and checkfs counters are therefore missing for phase 2. Next: rerun once #1511 is in (or with a
  kernel that has it), and with #1529 so boots do not hang.

## Phase 2 rerun (t243), VM 108 (x86_64, stock hrev60072+3365), 2026-12-22
Build b243: kernel, bfs and scsi from main 4e920a21cf (has #1593, page writer rests) + #1511 + #1613; kernel aefbf5d6,
bfs aa89604a, scsi be3efff6, all three proven loaded (md5). Same 9 extra 2 GiB disks, own snapshot, serial log.
- Detection: 10 cold boots, all 9 disks found every time (scsi1 at LUN 1 too: #1613 works), 17-28 s to ssh, no panic,
  no boot hang.
- Load (load.sh, T=300, all 9 disks): the disk guard stopped it after 2.4 min (one volume down to 71358 free blocks;
  stress-ng killed, copy loops told to stop). It still had not ended an hour later (LOAD TIMEOUT); ssh answered
  all the time. The serial log had "vnode N is busy!" lines until the rollback, about 32 a second over many vnodes
  (114702 in all), plus 468 "Could not find value in index size/last_modified" and 2 "Oh no, value N not found in
  fragments of node". No panic. Thread states were not captured (the load output is lost with the rollback), so
  it is not known yet what kept running: stress-ng processes that did not die, or a kernel retry loop. The
  12-18 laptop hang had the same picture and was the #1593 busy loop, but #1593 is in this build.
- The rollback left unused0-8 entries for the freed volumes in the VM config; removed by hand.
- t243b (same build, captures at 15/17/20 min): run 1 finished (load 4.5 min, stress-ng failed 0 on all 9, 0 bad copies,
  checkfs 0/0/0 on all 9; one transient "unmount busy", see the 12-18 follow-up). Run 2 hung again after the guard
  stopped the load (one volume nearly full). ps -as: 7 page writers (scsi/1/*, virtio) at 10-17% CPU each for 15 min,
  68 stress-ng threads surviving kill -9 with no semaphore as wait object, vnode undertaker idle; "vnode N is busy!"
  from AcquireUnreferencedStoreRef (vnode_store.cpp:167, canWait=false), one hot node per volume. Run 3: the VM did
  not come up after the disks were added (no panic in the serial; probably the #1529 boot hang, not checked).
- Cause: the cycle #1657 (vnode-free-discard, merged 2026-12-23) fixes (a growing write holds the BFS journal in
  Inode::WriteAt -> file_cache_write -> WaitIfOverQuota with no timeout; the undertaker waits for the journal in
  bfs_remove_vnode; the quota is full of a removed node's pages the page writer cannot get). #1593 alone does not
  break it; this tree lacked #1657. AirOS fixed the same with a timeout on that wait (kModifiedQuotaTimeout).
- t243c (same build, KDL over the Proxmox monitor at 15 min): hung on its first run; KDL in phase2-108/t243c-hang-kdl.txt.
  On one volume: cp (654) holds its "bfs journal" and waits on cvar "pguq" (the under-quota condition, WaitIfOverQuota);
  the vnode undertaker (17) waits for that journal: free_vnode -> bfs_remove_vnode -> Transaction::Start. Another
  volume's journal is held by stress-ng 775 (wait object not captured), with 16 stress-ng waiting in bfs_create ->
  Transaction::Start. The page writers sit in AcquireUnreferencedStoreRef -> get_vnode -> dprintf, queued on the
  "debug output" mutex: the busy-message flood itself costs a CPU. Confirms the #1657 cycle.
- t249 (b249 = + #1657, kernel 8c6025fe), 2026-12-22: runs 1 and 2 hung too, with no "vnode is busy" lines (#1657 works).
  KDL on run 2 (live): the two hung journals belong to /mnt/md1 and /mnt/md2, the two volumes on the virtio-scsi
  controller (target 0, LUN 0 and 1); the holders (stress-ng 640, cp 2253) wait in Inode::WriteAt for the inode lock,
  which only readers hold; 17 threads wait for the journal (unlink, rmdir, create, write_stat, the undertaker). The
  readers are not threads (KDL: phase2-108/t249-kdl-run2-*.txt): bfs_io() takes the inode read lock and its finished hook drops it, so in-flight I/O that
  never completes holds it. In every hang so far (t243c, t249 1 and 2) only the virtio-scsi volumes stopped; AHCI and
  virtio-blk volumes went on.
- Cause found in the driver (main 4e920a21cf, same in Haiku, AirOS, R5OS): virtio_scsi reports cmd_per_lun (128 on
  QEMU) as its queue size but runs one request at a time. A request for the other LUN that comes while one runs is
  turned away busy and requeued with a bus overflow; if the running request finished in that window, nothing clears
  the overflow and the bus sends nothing more. The t243c "pguq" wait may be the same stall seen from above (pages that
  never get written). Fix candidate: virtio-scsi-one-request 0c26036d05 (queue size 1), not pushed.
- t250 (b249, only 2 extra 2 GiB disks, 3 pairs, 2026-12-22): LUN 0+1 on one virtio-scsi controller (virtio-scsi-pci)
  hung 3 of 3; one controller per disk (virtio-scsi-single) 0 of 3 (stress-ng failed 0, the only bad copies were cp
  ENOSPC near full, counts match; full checkfs 0/0/0 on all volumes; 0 PANIC). So two devices on one virtio-scsi
  controller are the trigger. #1613 is not the cause: main already scans LUN 1 when LUN 0 exists.
- t251 (LUN 0+1 with the fix 0c26036d05): 0 of 3 hung; clean (see virtio-scsi-one-request/STATUS.md). 32-bit run next.

## USB phase, laptop (real hardware, x86_64, stock 2732), 2026-12-18
BFS volume "pwsoak" on the 2 TB Seagate USB disk (usb_disk driver), in a directory on the existing volume (no mkfs):
3 x stress-ng --filerace 2 --hdd 1 --hdd-bytes 512M -t 600, plus a 20 MB cp loop with md5 checks (usb-laptop/load.sh).
1.8 TiB free all the time, so the disk was NOT full.
- Hung: still running 45+ min after the 600 s limit. "page writer: /dev/disk/usb/0/0" at 2788 s CPU (3000 s later),
  constant "vnode N is busy!", 56 stress-ng processes and the cp stuck; usb_disk scheduler idle in wait
  (usb-laptop/ps-a-hang-excerpt.txt). The #1593 page writer busy loop on real hardware, with free space: same as
  dcbeckman's USB 2.0 reproduction in their #1593 approval (2026-12-18). Not a USB driver hang.
- SIGTERM did not end the stuck processes; `shutdown -r` waited for apps; `shutdown -r -q` rebooted cleanly.
- Afterwards: test directory removed, the volume unmounted; no checkfs (stock has the #1511 panic).

## Phase 1 rerun with #1511, VM 109, 2026-12-18 (run by perf-scaling)
Kernel 63e4d85d (main + #1593 + notifier fix + page-writer-failed-writes, as in the first rerun) + bfs 6a4b14fe =
main 1bc93cc89c + #1511, md5-checked on the VM. Same load.sh, 6 disks. Files: phase1-109-pw2/.
- No hang, no panic (0 PANIC/ASSERT lines; 524234 "vnode N is busy!" lines). stress-ng failed 0, rc 0 on all 6.
- Copies bad 34-299 per volume, together with many "No space left on device" (the disks filled), so these are short
  copies on a full disk, not shown to be wrong data.
- New: none of the 6 volumes could be unmounted after the load ("Device/File/Resource busy", twice each), with all
  load processes finished. So checkfs -c ran on mounted, busy volumes: 0 not allocated, 0 already set, exit 0 on all,
  but "could be freed" printed as huge numbers, e.g. 18446744073709542227 (= -9389 as uint64), -1008, -351, -1832:
  probably a negative count from checking a volume that is still changing, printed unsigned. Not analysed.
- The negative "could be freed" count is the used_blocks drift after aborted transactions, fixed by our open #1495
  (not in this build); checkfs holds the journal and allocator locks, so it is not the check racing the load.
- Open: why the volumes stay busy after the load (a leaked vnode reference, or the busy vnodes the page writer keeps
  retrying), and the negative "could be freed" count. Next: retry with a delay before unmount and look at the vnodes
  of the volume in KDL.

## Busy volumes follow-up, VM 109, 2026-12-18
Same kernel 63e4d85d and bfs 6a4b14fe as the #1511 rerun (rebuilt from the same inputs, md5 equal), same load, 6
fresh 3 GiB volumes. Change: after the load, list leftover processes, rm -rf the copies, sync, wait 10 s, then
unmount; retry after 60 s and after killing leftover stress-ng. Files: busy-109/.
- No leftover load processes. All 6 volumes unmounted on the first try. The "vnode N is busy!" lines (13630
  during the load) stopped once idle (0 in 10 s).
- So the earlier EBUSY was transient: that run unmounted right after rm -rf of the copies, with no sync or pause.
  Not a leaked reference. Open, low priority: whether unmount should wait for this instead of returning EBUSY (as
  Linux umount does); would need a run that unmounts at once and retries every second to measure how long it lasts.
- Copies bad 64-1034 per volume, again together with "No space left on device" (full disks).

## Phase 2 on main + #1817 (t317), VM 108 (x86_64, stock hrev60072+3596), 2026-12-24
Build b317 (VBox): main 574549a9fa (has #1511, #1593, #1613, #1657) + #1817 0c26036d05; kernel efe4b80d, bfs 8da14772,
scsi be3efff6, virtio_scsi 5ffa7162, 0 warnings in changed files; all four proven loaded (md5). Same 9 extra 2 GiB disks
(sata1-3, virtio0-3, scsi0-1 on one virtio-scsi controller = LUN 0 + 1), own snapshot, serial log.
- Boot: 17 s to ssh, all 9 disks found, 0 PANIC.
- Load (load.sh, all 9 disks), 3 runs with a reboot between: every run ended normally (the disk guard stopped the load
  after about 1.5 min when one volume got near full, as designed); stress-ng failed 0 on all 9 volumes in every run,
  0 bad copies, checkfs 0/0/0 on all 9 after every run. Serial log: 0 PANIC/ASSERT, 0 "vnode is busy",
  0 "Could not find value in index".
- Before (t243/t249/t250, without #1817): this load hung every time the two virtio-scsi devices shared a controller.
- Rolled back, the 9 volumes freed, config c6ad459a as before, key file 38d6f914. (phase2-108/t317.out)
Left for this item: #1817 to merge; the later phases (USB/NVMe/mixed fs/slow disk/hot unplug) per the plan above.

## USB phase rerun (t318), laptop (real hardware, x86_64, stock 3596 + kernel/bfs of main), 2026-12-24
Kernel efe4b80d + bfs 8da14772 from main 574549a9fa (has #1593, #1657; the b317 build), installed as a test package and
proven loaded (md5). Same usb-laptop/load.sh (volume check changed to the "fstest" volume on the 2 TB USB disk; own
directory, no mkfs), T=600: 3 x stress-ng --filerace 2 --hdd 1 --hdd-bytes 512M plus the 20 MB cp loop.
- No hang (the 12-18 stock run hung here): all three stress-ng finished in 10 min 3 s, failed 0, rc 0; copies 190
  bad 0; unmount rc 0; after remount the 5 kept files all matched; final unmount rc 0. Syslog lines since the start:
  0 PANIC/ASSERT, 0 "vnode is busy", 0 usb_disk/xhci lines. (The script's last whole-syslog count, 24, includes
  older boots.)
- Stock restored and booted (kernel b661f318, haiku package a5f9b537), key file 38d6f914. (usb-laptop/t318.out)

## Mount/unmount loop (t319), VM 108 (x86_64, stock 3596 + b317 build: main 574549a9fa + #1817), 2026-12-24
mloop.sh on the same 9 extra disks (md1-3 AHCI, md4-5 virtio-scsi LUN 0/1, md6-9 virtio-blk): per cycle, on all 9 at
once write a 20 MB file + sync + md5 check, delete the previous one; then unmount each (retry every 1 s, 5 tries),
remount, check the file again. 40 cycles per boot, 3 boots, full checkfs at the end. (A first try, t319-try1, was
invalid: my script read the device name from df with a pattern that missed Haiku's indented "Device:" line.)
- 3 x 40 cycles x 9 volumes: 0 unmount/remount failures, 0 files differing after remount, checkfs rc 0 and 0/0/0 on
  all 9 after every boot; 0 PANIC/ASSERT, 0 "vnode is busy" in the serial log.
- Finding: the first unmount try returned busy 177 times (63/60/54 per boot), 176 of them on the four virtio-blk
  volumes (md6 36, md7 56, md8 41, md9 43), 1 on md4 (virtio-scsi), 0 on AHCI. Every one succeeded on the retry
  1 s later. No process had a file open on the volume (all writers waited for), so something in the kernel keeps
  a reference for a short time after the I/O, apparently tied to virtio-blk. POSIX unmount(2)/umount(2) gives EBUSY
  only for files in use; Linux and the BSDs do not fail here. Next: a probe that catches the holder at the first
  busy (fdinfo -d, KDL vnode listing), and an A/B against stock.

## Busy-unmount probe (t320), VM 108, same build, 2026-12-24
mprobe.sh = mloop.sh, but at the first busy it retries every 50 ms (and runs fdinfo -d, which only listed the
kernel team's boot-volume descriptors: no process held the test volume), and it prints the syslog's unmount lines
at the end (the serial log stops after boot, so they are only in the syslog). Two boots of 40 cycles each.
- Every busy cleared after one 50 ms retry (64 and 66 busies; all on the virtio-blk volumes md6-9).
- The refusing check is the ref count in fs_unmount(): all 66 lines "fs_unmount(): inode 524288 is still
  referenced", the same id on every volume. 524288 = allocation group 8, start 0 with ag_shift 16 = the root
  directory (AllocateForInode puts a directory 8 groups after its parent). So a short extra reference on the
  root vnode, not on the file just written/read.
- Ruled out as the cause: the IORequest::NotifyFinished() order (waiters woken before the finished callbacks, so
  bfs's iterative_io_finished_hook puts the *file* node after the reader returns): that would show the file's id.
- Not found: who holds the root vnode for < 50 ms after all writers were waited for. Candidates: team teardown of
  the waited subshells finishing after wait() returns (cwd/descriptors), entry cache / node monitor, the vnode
  undertaker freeing the removed previous file. Next if it is picked up: KDL "vnode" on the root at the first
  busy, or a kernel tracing build; and the same loop on stock to see if it is older than the merged vfs PRs.
- Impact: harmless (unmount(2) fails with EBUSY for < 50 ms; a retry works; no data effect). Low priority; parked.

## Mixed file systems (t321), VM 108, same build, 2026-12-24
mixload.sh = load.sh with FAT32 (mkfs -t fat, 4 KiB clusters) on md2 (AHCI), md5 (virtio-scsi) and md7 (virtio-blk),
BFS on the other six. One boot (the runner stops after a hung run).
- Hung on run 1, on the three FAT volumes only. The BFS volumes all finished: stress-ng failed 0 rc 0, 0 bad copies.
  The guard stopped the load at 1.6 min (md9 nearly full); 15 min later the stress-ng on md2/md5/md7 were still
  there (parents in wait_for_child, 12 children "wait"), plus cp to /mnt/md2 and /mnt/md5; kill -9 left 24
  stress-ng threads alive. Syslog: only 78 "fat: dosfs_write: Interrupted system call" (from the kills), no
  error. 0 PANIC. KDL got only the parents' stacks (wait_for_child), not the stuck children or cp: next time bt
  the children and cp and "waiting | grep rw" / mutex holders.
- Same three controllers that ran BFS fine, so a FAT driver hang under load, probably one of perf-scaling's known
  open FAT deadlocks (IN-PROGRESS: extendfile flush vs the page writer; dosfs_sync vs the page writer). Handed to
  perf-scaling (FAT owner) with these files (phase2-108/t321/).

## Slow disks (t322), VM 108, same build (main 574549a9fa + #1817), 2026-12-24
load.sh (BFS on all 9) with two disks throttled by Proxmox: sata1 and virtio0 at 5 MB/s read/write and 50 IOPS
(mbps_rd/mbps_wr/iops_rd/iops_wr). 3 runs, one boot, 30 min before a hang capture.
- No hang: every run ended normally (the guard stopped the load after 1-1.5 min when a fast volume got near full).
  stress-ng failed 0, rc 0 on all 9 volumes in all 3 runs; checkfs 0/0/0 on all 27 volume checks; 0 PANIC/ASSERT,
  0 "vnode is busy". The throttled volumes managed only 3-8 copies per run, against 23-80 on the others.
- 10 bad copies on md9 in run 1, all cp "No space left on device" (that volume filled before the guard saw it):
  short copies on a full disk, not wrong data.
- Rolled back, volumes freed, config as before. (phase2-108/t322.out)

## Low memory (t324), VM 108 memory 1024 MB (set under the snapshot), same build, 2026-12-24
load.sh, BFS on all 9 extra disks, 3 runs, one boot.
- No hang: every run ended normally (guard after 1.1-1.4 min). stress-ng failed 0, rc 0 on all 9 in all runs;
  checkfs 0/0/0 on all 27 checks; 0 PANIC/ASSERT, 0 "vnode is busy". Fewer copies than with 4 GiB (5-24 per run).
- 1 bad copy (md8, run 2): cp "No space left on device", a short copy on a full volume.
- One unmount after run 2 failed busy (md1, AHCI; load.sh tries once, no retry), so that volume was checked while
  still mounted (clean). Probably the same short root-vnode busy as t319/t320, here on AHCI.
- Rolled back (memory 4095 again, config c6ad459a), volumes freed. (phase2-108/t324.out)

## Plan status, 2026-12-24
All phases run on main + #1817 (x86_64): load, USB (laptop), mount/unmount loop, mixed file systems, slow disks, low
memory. Open from it: #1817 to merge (approved); the FAT hang with mixed file systems (t321, handed to perf-scaling,
FAT owner); the short busy unmounts (t320, harmless, parked). 32-bit phase 1 was done on 12-18 (virtio-blk is not
packaged for 32-bit, a feature gap).
