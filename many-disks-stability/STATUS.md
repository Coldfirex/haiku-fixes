# many-disks-stability (TODO "Stability with many disks attached", user request 2026-12-15)

Owner: PR watcher session (47b9bf). Phase 1 done on VM 109 (32-bit) 2026-12-18; x86_64 and the later phases not yet.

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
