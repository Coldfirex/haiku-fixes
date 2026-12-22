# ahci: report failed reads and writes (nvmm-audit)

Commit 84952359b5 on main 4e920a21cf (merges cleanly on main 88374a7ef7), local branch, not pushed.

Bug: sata_request::Finish() sets SCSI_REQ_CMP_ERR for a failed READ/WRITE DMA but leaves the device status GOOD with no
sense data, so scsi_periph's periph_check_error() takes it for success: the transfer ends B_OK with nothing moved. A write
that never reached the disk looks like a short write ("No space left on device" from dd on the raw device), a failed read
like an early end (rc 0, 0 bytes). The page writer and #1774 never see the error. Fix: CHECK CONDITION + sense data mapped
from the ATA error register (as the ATA bus manager does) for READ/WRITE DMA (and EXT) only; other commands unchanged, as
some devices fail commands they do not support.

## Duplicate search 2026-12-22
RenkuOS open/merged PRs ("ahci error", "sata_request", "ahci sense"): none. Same code in RenkuOS main, Haiku master,
AirOS master (moved down by 9287b70490, unrelated ARM64 work) and R5OS main. Haiku's last changes to the file:
ffd36865cf (2018, FIS device/LBA bits from FreeBSD) reverted by c2dbeb9d31 (boot failures, #14272): different code,
not error reporting.

## Tests
t247 (VM 109, x86_gcc2h, kernel main + #1774 v2, QEMU blkdebug 256 MiB disk on ahci0.3: write EIO at 100/150/200 MiB,
read EIO at 80 MiB), 3 runs, stock ahci vs fix:
- raw: stock write past the bad sector "No space left on device", read rc 0 / 0 bytes; fix: both "General system error",
  reads and writes elsewhere fine.
- 230 MiB BFS write without fsync: stock 0 page writer lines (errors hidden); fix 12-13 lines, volume usable, sync rc 0.
- short-write phase (iomix + truncate loop on the scratch): 0 lines with both.
- full checkfs exit 0, 0/0/0, on all volumes (runs 2, 3); 0 PANIC.
Next: t252 x86_64 on VM 108 (b252 ahci ee51bdda + kernel f0b972a0), then REVIEW.md, PR (needs #1774 to show the page
writer side; the raw-device results stand alone).

## 2026-12-22: x86_64, healthy disk, end-of-disk reads, review
- t252 (VM 108 x86_64, kernel main 4e920a21cf + #1774, VBox build, ahci ee51bdda): same as t247 on 32-bit: stock hides
  the errors (raw write ENOSPC, read rc 0 / 0 bytes, 0 page writer lines); fix: "General system error", 13 page writer
  lines; checkfs exit 0 (0/0/0) everywhere; 0 panics.
- t266 (VM 108, kernel main d189dfbbeb e7d90381, plain 3 GiB disk on ahci0.3), stock ahci 2c2e3215 vs fix ee51bdda:
  raw 1 GiB write 745-895 / 850-877 MB/s, read 791-893 / 861-877 MB/s; stress-ng filerace, dir, rename, metamix,
  hdd, iomix (2 x 2 min each): failed 0 with both; checkfs -c exit 0 after each; 20 x 50 MB copies after a remount:
  0 bad with both; 0 panics.
- t268 (64 MiB disk on ahci0.3, 96 MiB disk on an added virtio-scsi controller): reads past the end of the raw disk.
  Nothing clips them (devfs only for partitions, scsi_disk not), so the drive answers ABRT (QEMU, error 0x04).
  Stock: 0 bytes, no error; whole-disk dd rc 0. Fix: "General system error"; whole-disk dd copies all 64 MiB, then
  rc 1. virtio-scsi (either ahci): already "General system error" and dd rc 1. The fix's mapping is the ATA bus
  manager's (ATAChannel.cpp 681-724: same keys and codes); scsi_periph retries ABORTED_COMMAND 3 times, and each failed
  try re-probes the AHCI port (as stock already does once): 193 ahci syslog lines with the fix vs 49 stock for the
  4 past-end reads. Same as IDE disks under the ATA bus manager. Not changed; to be named in the PR.
- Completeness review: reads and writes use only READ/WRITE DMA (EXT) (AHCIPort.cpp 1011-1022; no NCQ); FLUSH,
  IDENTIFY and DATA SET MANAGEMENT unchanged (some devices fail unsupported commands); sense size 64 =
  SCSI_MAX_SENSE_SIZE; SCSI_DIS_AUTOSENSE honoured; ATAPI path unchanged.
- Real hardware: none available (laptop SATA controller in RAID mode with no disks; others NVMe).
- AHCI and SCSI code unchanged between 4e920a21cf and df33b144cd.
Next: 32-bit healthy-disk run, REVIEW.md, PR.
