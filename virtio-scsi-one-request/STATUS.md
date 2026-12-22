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
