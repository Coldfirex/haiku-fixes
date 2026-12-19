# scsi_periph: keep 10 byte reads after an LBA out of range

One read past the end of a SCSI disk made that disk unusable past its first GiB until the next boot.

`read_write()` in scsi_periph switched a device to 6 byte READ/WRITE commands for good after any ILLEGAL REQUEST answer to a READ(10) or WRITE(10). The idea was that the device does not know 10 byte commands. But a device also answers ILLEGAL REQUEST, with LBA OUT OF RANGE, to a read past its end, and any program can send one through the raw device (`dd` with a large `skip`, a size probe, a partition tool). After that, every transfer that starts above sector 0x200000 (1 GiB with 512 byte sectors) fails with B_BAD_VALUE, because a 6 byte command cannot address it ("no way to break the 21 bit address limit" in io.cpp). On a 3 GiB BFS volume this showed up as "could not read block 524289: Invalid Argument", mkdir failing with "General system error", and an unmount that hung.

The change: fall back to 6 byte commands only when the sense data says INVALID COMMAND OPERATION CODE (ASC/ASCQ 20h/00h). Any other illegal request fails that one transfer, as before, but no longer changes how later transfers are sent. A new helper, `is_invalid_opcode()`, reads the ASC and ASCQ only if autosense data is valid and long enough to hold them.

This also helps CD and DVD drives: scsi_cd's `test_capacity()` reads near the end of the disc on purpose and expects ILLEGAL REQUEST there. Before this change, such an answer also switched the drive to 6 byte commands.

## Found by / Standard / Other systems

Found by a stability test with many disks attached to a VM: my own size check read one MiB past the end of a virtio-scsi disk, and the BFS volume on it failed right after.

- SPC-4 additional sense codes: 20h/00h is INVALID COMMAND OPERATION CODE, 21h/00h is LOGICAL BLOCK ADDRESS OUT OF RANGE.
- Linux does the same: `scsi_io_completion_action()` in drivers/scsi/scsi_lib.c clears `use_10_for_rw` only when the command was READ(10) or WRITE(10) and the sense code is INVALID_COMMAND_OP_CODE. Its comment names the read past the end case.
- Haiku, air/OS and R5OS have the same code as RenkuOS. No open or merged RenkuOS PR touches it.

## Revert plan

One commit, one file (src/add-ons/kernel/generic/scsi_periph/io.cpp): `git revert` it. Nothing else depends on it.

## How this was tested

Proxmox VMs with QEMU, q35, a 3 GiB test disk on the "virtio-scsi-pci" controller (Red Hat Virtio SCSI, PCI 1af4:1004). The tests used the hrev60072+2732 nightly, with only scsi_periph replaced by one built from main 1bc93cc89c with and without this change (no new warnings). Before each test round I checked that the installed and loaded module was the one just built.

Sequence: read 1 MiB at 2000 MiB, read 1 MiB at 3072 MiB (past the end), then read at 2000 MiB again.

| | without this change | with it |
|---|---|---|
| x86_64: read at 2000 MiB after the read past the end | 0 bytes (also at 1100 MiB) | 1 MiB |
| x86_gcc2 (32-bit): read at 2000 MiB after the read past the end | 0 bytes | 1 MiB |

With the change, on both architectures: create a BFS volume on the disk, read past the end once, then mkdir works, a 2.5 GiB file has the same checksum after a remount, `checkfs -c` reports 0 blocks not allocated, 0 already set and 0 that could be freed, and the unmount succeeds. On an AHCI disk, a read past the end and reads before it behave as before.

I have no real SCSI, SAS or SATA hardware that goes through scsi_periph here, so this was tested on QEMU only.

## Known limits

A device that answers an unknown READ(10) with some other sense code than 20h/00h, such as INVALID FIELD IN CDB, is no longer switched to 6 byte commands, and its reads fail. SCSI-2 and later devices must support READ(10), and Linux has the same rule.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
