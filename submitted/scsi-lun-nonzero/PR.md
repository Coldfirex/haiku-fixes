# scsi: find and use devices at LUNs other than 0

A disk on a virtio-scsi controller is not found unless it is at LUN 0. Proxmox puts each disk of its virtio-scsi-pci controller at target 0 and LUN = disk index, so a VM with only scsi1 shows no disk, and with scsi0 and scsi1 only scsi0 shows up.

Three bugs in the SCSI bus manager were in the way. All three must be fixed before such a disk can be used:

- The bus scan stopped at a target when LUN 0 reported no device. QEMU answers INQUIRY for an empty LUN 0 with peripheral qualifier 001b and device type 1Fh, which means "this target has logical units, but none here". The scan now goes on to the other LUNs in that case only. Any other failure at LUN 0 still ends the scan of that target. `scsi_periph_qual_not_connected` had the reserved value 2 and is now 001b; nothing used it.
- `scsi_scan_get_inquiry()` did not clear the CDB. For LUN 0 the TEST UNIT READY before it had cleared it, but for every other LUN byte 3 held whatever was in the CCB (`cc` in a debug log). SPC-3 reads bytes 3 and 4 as the allocation length, so QEMU answered with VIRTIO_SCSI_S_OVERRUN. The CDB is now cleared first, as `vpd_page_inquiry()` in scsi_periph already does.
- `scsi_async_io()` wrote the LUN into bits 5-7 of CDB byte 1 of every command. SCSI-3 and later use those bits for other fields, such as RDPROTECT in READ(10), and QEMU rejects such a READ, so the disk at LUN 1 was found but every read failed. The LUN is now copied only for devices that report SCSI-2 or older, or no version (0). That keeps ATAPI, the ATA bus manager's devices (they report 2) and devices still being scanned as they were. At LUN 0 nothing changes, because the peripheral drivers clear the CDB before they fill it in.

What I am unsure about: I could only test with QEMU's virtio-scsi. I have no real parallel SCSI or SAS hardware with devices at LUNs other than 0.

## Found by / Standard / Other systems

Found when a disk attached to a test VM as scsi1 did not show up. Debug logging in the scan showed the empty LUN 0 answer (byte 0 = 0x3f), then status 0x12 (SCSI_DATA_RUN_ERR, from VIRTIO_SCSI_S_OVERRUN) for INQUIRY at LUN 1 with stale CDB bytes, and the read failures after that.

- SPC-4, standard INQUIRY data: peripheral qualifier 001b means a device could be at this LUN, but none is connected.
- SPC-3 and later: the INQUIRY allocation length is two bytes, bytes 3 and 4. SBC-3: READ(10) byte 1 bits 5-7 are RDPROTECT.
- Linux does the same in all three places (drivers/scsi/scsi_scan.c). `scsi_probe_and_add_lun()` treats qualifier 1 with type 1Fh as "target present" and scans on. `scsi_probe_lun()` builds INQUIRY in a zeroed buffer. `scsi_add_lun()` sets `lun_in_cdb` only for SCSI-2 and older.
- Haiku, air/OS and R5OS have the same code in all three places. It dates back to the original bus manager import (1450572a5d, 2004).

## Revert plan

One commit, three files (device_scan.cpp, scsi_io.cpp, headers/private/drivers/scsi_cmds.h): `git revert` it. Nothing else depends on it. The header constant is private and had no users.

## How this was tested

Proxmox VMs with QEMU 11.1.3, q35, controller "virtio-scsi-pci" (Red Hat Virtio SCSI, PCI 1af4:1004), with 1 GiB test disks. The tests used the hrev60072+2732 nightly, with only the scsi bus manager replaced by one built from main f975fabb3d with and without this change. Before each test round I checked that the installed and loaded module was the one just built.

| | without this change | with it |
|---|---|---|
| x86_64, disk at LUN 1 only | not found | found |
| x86_64, disks at LUN 0 and LUN 1 | only LUN 0 found | both found |
| x86_gcc2 (32-bit), disk at LUN 1 only | not found | found |
| x86_gcc2 (32-bit), disks at LUN 0 and LUN 1 | only LUN 0 found | both found |

On each disk that was found, with this change: create a BFS volume, write 300 MiB and 2,000 small files, compare checksums after a remount, and run `checkfs -c`. Every disk had the same checksums after the remount, and checkfs reported 0 blocks not allocated, 0 already set and 0 that could be freed. The AHCI boot disk, the SATA disk and the NVMe disk worked as before. A cold boot to ssh took 18 s with this change and 18-19 s without it, so scanning the 256 LUNs of target 0 costs no visible time.

## Known limits

- Commands sent from userland with B_RAW_DEVICE_COMMAND to a SCSI-3 or later device now keep the bits 5-7 of byte 1 that the caller set. Before, they were overwritten with the LUN. This is the same as on Linux.
- Hot-plugging a virtio-scsi disk into a running system still needs a rescan. This change does not add one.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
