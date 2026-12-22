# virtio_scsi: take one request at a time (nvmm-audit)

Commit 0c26036d05 on main 4e920a21cf (merges cleanly on main 88374a7ef7), local branch virtio-scsi-one-request.

Bug: PathInquiry() reports hba_queue_size = cmd_per_lun (128 on QEMU), but ExecuteRequest() has one VirtioSCSIRequest
and waits for it. With two devices on one controller, a request for the other device comes while one runs: Start() fails
the trylock, scsi_io() requeues it with bus overflow. If the running request finished in that window,
scsi_request_finished() found no overflow to clear; the overflow set afterwards (bus->lock_count) is never cleared and the
bus sends nothing more. Every request to both devices waits for good; BFS journal holders then wait on inode locks held by
the in-flight bfs_io() requests. Fix: hba_queue_size = 1.
Found in the many-disks phase 2 (see many-disks-stability/STATUS.md, t249/t250).

## Duplicate search 2026-12-22
No open RenkuOS PR touches busses/scsi/virtio. Haiku master, AirOS master, R5OS main: same hba_queue_size line and the
same trylock/B_BUSY in VirtioSCSIRequest::Start().

## Tests
- t250 (VM 108, b249 = main + #1511 + #1613 + #1657, 2 disks only): LUN 0+1 on one controller hung 3 of 3; one
  controller per disk 0 of 3.
- Build: VBox x86_64, virtio_scsi 5ffa7162, 0 warnings; objdump: PathInquiry stores the constant 1 (stock reads
  fConfig.cmd_per_lun).
- t251 (same as t250 LUN 0+1, with the fix; loaded md5 virtio_scsi 5ffa7162, kernel 8c6025fe, bfs aa89604a), 3 runs:
  0 of 3 hung (stock driver: 3 of 3). stress-ng failed 0, copies 64-82 per volume, 0 bad; full checkfs 0/0/0 both
  volumes each run; 0 PANIC; rolled back, volumes freed.
Next: t253 32-bit (VM 109, queued): stock vs fix virtio_scsi on stock 3092, LUN 0+1, 1 GiB raw read speed + load x2
  each; then REVIEW.md, PR.

## 2026-12-22: 32-bit runs (t253, VM 109, built on the VM)
- Runs 1-2: only one disk seen: main's SCSI bus manager does not scan LUN 1; #1613 (scsi-lun-nonzero) is needed.
- Run 3 (main 4e920a21cf + #1613 scsi, stock kernel 3092): stock virtio_scsi HUNG under load 1 (2 x BFS on LUN 0+1,
  stress-ng filerace+hdd and cp/compare): stress-ng still running 15 min after a 300 s run, every scsi/page writer
  thread waiting, 0 panics. Same as x86_64 t250. Script stopped at the first hang; reordered to run the fix first.
- Run 4 (fix first, stock kernel and BFS 3092): the load got through the I/O, then the load's checkfs panicked:
  ASSERT vfs.cpp:1109 oldRefCount > 0 in put_vnode <- FileSystemVisitor::Next <- bfs_ioctl (checkfs Repair), after
  filerace. That is #1511 (bfs-visitor-vnode-refs, merged), missing from stock 3092's BFS: not this fix.
- Run 5 queued: kernel_x86 + bfs from main d189dfbbeb (has #1511) + #1613 scsi, virtio_scsi fix then stock.
- Run 5 (kernel_x86 e4783fb7 + bfs from main d189dfbbeb + #1613 scsi): fix (virtio_scsi d21d06a3) passed load 1 and 2
  on LUN 0+1 (stress-ng filerace+hdd failed 0 on both volumes; copies 83/72 and 54/44, 0 bad; GUARD stopped each load
  early when a volume got full); 0 PANIC. The stock half then saw only LUN 1 ("NOT 2 DISKS"): stopped.
- Run 6 (stock only, kernel_x86 e502bf27 + bfs e0289a69 + scsi a1487062 from main + #1613, built on the VM; virtio_scsi
  ca57a67b): HUNG in load 1. stress-ng still running 15 min after start; every scsi scheduler/notifier and page writer
  thread waiting; ssh fine; 0 PANIC. Rolled back, temporary volumes removed.
- So on 32-bit: stock hung 2 of 2 (runs 3, 6), fix 0 of 2 loads (run 5) and passed run 4's I/O.
- Speed: 1 GiB raw read on one disk: fix 688/702 MB/s (run 5), stock 816 MB/s / 1.0 GB/s (run 6): different kernel
  builds and VM 109's disk is spinning: no conclusion. A same-kernel A/B (raw read/write, one disk and both disks,
  5 reps) goes before the PR (hba_queue_size 1 may cost throughput).
- t274 speed A/B (VM 109, spinning disk, one kernel c83f1404 for both, built on the VM; stock fix stock fix, md5
  loaded; temporary 2 GiB disks LUN 0+1): raw read 1 GiB one disk stock 715-973 / fix 714-960 MB/s; raw write 512 MiB
  stock 290-326 / fix 279-325 (round 2) but 124-186 (round 4); both disks read at once stock 339-407 / fix 186-432 MB/s
  per disk. No hang (raw concurrent reads do not trigger it), 0 PANIC, rolled back. Inconclusive: fix round 4 writes
  ran while t272b on VM 108 wrote heavily to the same host storage. By design no cost is expected (stock has one
  request object too; the fix only stops the SCSI layer offering more, which Start() turned back with B_BUSY).
  Rerun with more rounds at a quiet time (other VMs idle) before the PR.
- t274b speed rerun (VM 109, one kernel e701e46d, 6 rounds alternating, 5 reps, host load logged; VMs 102 108 109 110
  running throughout). Speed follows host load, not the driver. Quiet rounds (load 2.5-4.6): raw write 512 MiB stock
  154-321 / fix 289-326 MB/s (one fix rep 53 MB/s); raw read 1 GiB stock 760-946 / fix 764-901; both disks read at once
  stock 386-468 / fix 427-479 per disk. Busy rounds (load 7.4 stock5, 10.7 fix4) were slow for both. No hang, 0 PANIC,
  rolled back. Conclusion: no measurable cost (as expected: stock also has one request in flight).

## Completeness review, 2026-12-22
- Paths: PathInquiry only; no error path, lock or lifetime change. ExecuteRequest()/Start() unchanged (Start() still
  answers B_BUSY, now never reached by the bus manager in normal use).
- Siblings: ata (ATAChannel) and ahci already report 1; hyperv reports HV_SCSI_MAX_REQUESTS (2) with 2 request
  objects: consistent. The bus manager race (overflow set after the last request finished, never cleared) stays: named
  in the PR as a follow-up (scsi_requeue_request() or several requests in virtio_scsi).
- 32/64-bit: a constant; tested on both. Style: comment says why; 80 columns.
- Merges cleanly with main b2f4bd0324.

## REVIEW.md pass, 2026-12-22 (fetched today)
- §1: Signed-off-by + Assisted-by in the commit; no ported code; tests + summary in PR.md; hardware named (QEMU
  virtio-scsi-pci 1af4:1004, QEMU 11.1.3, Proxmox VE 9.3; no physical device exists).
- §2: 1 file, +6/-1. §3/§4: src/add-ons/kernel/busses/** = high-risk: 2 approvals, stress run (stress-ng load on
  both archs), revert plan (in PR.md). Real hardware: virtual-only device, stated.
- §3 Tier 1: x86_64 (t250/t251) and x86 gcc2 built on the VM (t253 runs 3, 5, 6; t274/t274b speed).
- §9: no error path/lock/lifetime/width/ABI change; reproduction described.
Ready: PR.md written; open the PR.

## Submitted 2026-12-22 as RenkuOS/Source#1817
Branch Coldfirex:virtio-scsi-one-request = 0c26036d05 (on main 4e920a21cf; merges cleanly on b2f4bd0324). Body = PR.md
without the title line.
