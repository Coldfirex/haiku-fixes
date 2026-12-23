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

## 2026-12-23: REVIEW.md pass (PlanAndGovernance 276548e), PR.md draft
- §1: Signed-off-by + Assisted-by; no ported code (the sense mapping follows RenkuOS's own ATAChannel.cpp); tests and
  summary in PR.md. §2: 1 file, +59/-15.
- §3/§4: src/add-ons/kernel/busses/** = driver/bus module and high-risk: 2 approvals, stress run (t266 stress-ng),
  revert plan (PR.md), REAL HARDWARE + model and PCI ID: QEMU ICH9 AHCI 8086:2922 named; no real SATA disk on a real
  AHCI controller here (laptop: controller in RAID mode, no SATA disk; other machines NVMe or virtual). Open: needs
  the user's decision (hardware, or post with the gap stated).
- §3 Tier 1: x86_64 (t252, t266, t268) and x86 gcc2 (t247; healthy disk t282 running).
- §9: error path only sets status and sense (no lock, lifetime or allocation); sense copy bounded by
  min(sizeof(ccb->sense), sizeof(scsi_sense)), sense_resid from SCSI_MAX_SENSE_SIZE; uint8/uint16 only, no width
  issue; no ABI change; reproduction described.
- Merges cleanly with main 1de195b389. #1774 merged, so the page writer side shows on plain main.

## t282 (VM 109 x86 gcc2 hybrid, built on the VM from main 1de195b389: kernel_x86 bfe702e4, ahci stock af213f05 /
fix 57f19d80 (tree 089537500f, 0 sata_request warnings); plain 3 GiB disk on ahci0.3; md5 loaded), 2026-12-23
- raw 1 GiB: stock write 826/939 MB/s, read 996 MB/s / 1.0 GB/s; fix write 907/935 MB/s, read 1.0/1.0 GB/s.
- stress-ng filerace, dir, rename, metamix, hdd, iomix (2 x 2 min): failed 0 with both; checkfs -c exit 0 after each.
- 20 x 50 MB copies after a remount: 0 bad with both; checkfs exit 0. 0 PANIC/ASSERT (syslog and serial).
- 1 ahci line per run: READ DMA EXT (0x25) ABRT from the test's own probe one MiB past the end of the disk (finds
  the 3 GiB disk); same with both drivers, see t268.
- Rolled back (kernel b4583a43, config 12b921cc), VM 109 released.
All tests done; only open item: real hardware (user decision).

## 2026-12-23 ~09:15Z
User decision (relayed by bfs-reset): post with the real-hardware gap stated. PR.md "Real hardware" paragraph now says so. Push + PR creation blocked by auto mode (decision was relayed, not typed by the user); waiting for the user to confirm directly.

## 2026-12-23
Opened as #1895 (branch Coldfirex:ahci-report-rw-errors at 84952359b5, merges cleanly with main 1de195b389) after the user confirmed directly ("yes"): posted with the real-hardware gap stated.

## 2026-12-23 11:01Z review
12akakor (comment, not yet approval): code OK, cause and mapping confirmed against ATAChannel::FinishRequest(). Approves after request 1: a run on a real AHCI controller with a SATA disk (model + PCI ID in the description), healthy-disk part plus one read past the end of the raw disk. Non-blocking: host-side errors (PORT_INT_IF/HBF/HBD/OF) still end as success (follow-up, line added); injection only covers the ABORTED COMMAND branch (said in the tests now); a failed FLUSH CACHE is still reported as success (an issue would help). Description updated the same day. Open: real hardware needs a machine from the user (the laptop controller is in RAID mode with no SATA disk).
