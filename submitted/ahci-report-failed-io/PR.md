ahci: report failed reads and writes

When a SATA disk on the AHCI driver fails a read or a write, the error never reaches the caller. `sata_request::Finish()` sets `SCSI_REQ_CMP_ERR` but leaves the device status GOOD and gives no sense data, so `scsi_periph`'s `periph_check_error()` takes the command for one that succeeded. The transfer ends with `B_OK` and nothing moved: a write that never reached the disk looks like a short write (`dd` to the raw device stops with "No space left on device"), and a failed read like one that ended early (rc 0, 0 bytes). The page writer never sees a failed write, so data is lost without a log line.

The change reports the errors of READ DMA and WRITE DMA (and their EXT forms) with CHECK CONDITION and sense data, mapped from the ATA error register in the same way as the ATA bus manager (`ATAChannel.cpp`): interface CRC, write protected, uncorrectable, invalid address (IDNF), aborted, other. These are the only commands the driver uses for reads and writes (no NCQ). Errors of other commands (FLUSH CACHE, IDENTIFY, DATA SET MANAGEMENT) are still not reported, because some devices fail commands they do not support. `SCSI_DIS_AUTOSENSE` is honoured; the ATAPI path is unchanged. It replaces the commented-out TODO block at the same place.

## Dependencies and related changes

- None; merges cleanly with main. With #1774 (merged) the page writer now logs the failed writes this change reports.
- Reads past the end of a raw disk: nothing clips them before the drive (devfs clips only partitions), so the drive answers ABRT. Stock returned 0 bytes with no error; with this change it is "General system error", as virtio-scsi already reports. `scsi_periph` retries ABORTED COMMAND 3 times and each failed try re-probes the AHCI port, as with IDE disks under the ATA bus manager: more syslog lines (193 vs 49 for 4 past-end reads), no other effect. Not changed here.
- Not changed here (follow-up): errors on the host side can still end as success. For PORT_INT_IF, PORT_INT_HBF, PORT_INT_HBD and PORT_INT_OF, `InterruptErrorHandler()` sets `fError` and `WaitForTransfer()` returns `B_ERROR`, but `ExecuteSataRequest()` only checks for `B_TIMED_OUT`; if the task file then has no ERR or DF bit, `Finish()` reports `SCSI_REQ_CMP`. This predates the change, and `fError` can also be set while no command is active, so it needs its own fix. A failed FLUSH CACHE is also still reported as success (see above).

## Found by / Standard / Other systems

- Found while testing #1774 with QEMU `blkdebug` error injection on an AHCI disk: the page writer logged nothing for writes that failed.
- SCSI Primary Commands (SPC) sense data with CHECK CONDITION; SAT (SCSI/ATA Translation) maps the ATA error register to sense keys in the same way.
- Linux `libata` (`ata_to_sense_error()`), FreeBSD CAM `ata_da`/`ahci` and the RenkuOS ATA bus manager all report failed reads and writes as errors.
- Haiku has the same code.

## Revert plan

Revert the commit; the driver is self-contained and nothing on disk changes. Failed reads and writes on AHCI disks then again end as successes with no data moved.

## How this was tested

QEMU 11.1.3 / Proxmox VE 9.3, q35 machine, built-in ICH9 AHCI controller (PCI 8086:2922). md5 of the loaded kernel and driver checked after each reboot.

Error injection (QEMU `blkdebug` on a 256 MiB disk on `ahci0.3`: write EIO at 100, 150 and 200 MiB, read EIO at 80 MiB), stock driver vs this change:

| | stock | with this change |
|---|---|---|
| `dd` write to the raw disk past a bad sector | "No space left on device" | "General system error" |
| `dd` read of the raw disk past a bad sector | rc 0, 0 bytes | "General system error" |
| reads and writes elsewhere | fine | fine |
| 230 MiB BFS write without fsync | 0 page writer lines (errors hidden) | 12-13 page writer lines, volume usable, `sync` rc 0 |
| full `checkfs` on every volume | exit 0 | exit 0 |

The injected errors all take the ABORTED COMMAND branch of the mapping: QEMU answers a `blkdebug` EIO with ABRT, which gives `B_ERROR` ("General system error"). The medium, hardware, CRC, write-protect and IDNF branches are not covered by these tests; they use the same sense keys and codes as the ATA bus manager.

x86 gcc2 hybrid VM (32-bit, built on the VM; t247, 3 runs) and x86_64 VM (t252): same results.

Healthy disk (plain 3 GiB disk on `ahci0.3`), stock vs this change: raw 1 GiB write 745-895 / 850-877 MB/s, read 791-893 / 861-877 MB/s (same within noise); stress-ng `filerace`, `dir`, `rename`, `metamix`, `hdd`, `iomix` (2 x 2 min each) failed 0 with both, `checkfs -c` exit 0 after each; 20 x 50 MB copies compared after a remount: 0 bad with both; 0 panics. Same on x86_64 (t266) and on the x86 gcc2 hybrid (32-bit, built on the VM; t282).

Real hardware: not tested. There is no SATA disk on a real AHCI controller in this test setup (the only machine with an AHCI controller, a Dell XPS 15 9560, has it in RAID mode with no SATA disk attached; the other machines use NVMe or are virtual). All results above are from the QEMU ICH9 AHCI controller (8086:2922). REVIEW.md §3 asks for a real-hardware run on driver changes; this is the gap. A run on any real AHCI controller with a SATA disk (healthy-disk part at least: raw read/write speed, stress-ng, checkfs) would close it.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

