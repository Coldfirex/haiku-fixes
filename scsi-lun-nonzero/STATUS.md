# scsi-lun-nonzero (was scsi-scan-lun0-not-connected)

State: 32-bit (VM 109) TESTED 2026-12-18, x86_64 (VM 108) not yet tested, not submitted. Branch
scsi-scan-lun0-not-connected on main f975fabb3d, one commit fbbef303aa "scsi: find and use devices at LUNs other than
0" (worktree scratchpad/wt-scsi). Patch: 0001-scsi-find-and-use-devices-at-LUNs-other-than-0.patch. Owner: PR watcher
session (47b9bf), TODO item "virtio-scsi: disks on the Proxmox virtio-scsi controller are not found".

## Bug
A disk attached to a Proxmox VM on a virtio-scsi-pci controller at any LUN but 0 is never usable. With only scsi1
it is not found; with scsi0 + scsi1 only scsi0 is found (VM 108, 2026-12-14; reproduced on VM 109, 2026-12-18).
Proxmox attaches every disk of a virtio-scsi-pci controller as target 0, LUN = disk index
(PVE/QemuServer/DriveDevice.pm:105: "channel=0,scsi-id=0,lun=$drive->{index}").

Three bugs, all on the way from "disk at LUN n > 0" to "readable disk"; the first test (fix 1) fixed only the first
and the disk still did not show up, a debug build found the second, and the data test found the third.

1. Scan stops at LUN 0 (device_scan.cpp, scsi_scan_bus()/scsi_scan_lun()). QEMU answers INQUIRY for an empty LUN 0
   with byte 0 = 0x3f (peripheral qualifier 001b, type 1Fh: hw/scsi/scsi-bus.c scsi_target_emulate_inquiry()).
   scsi_scan_lun() accepted only qualifier 0 and scsi_scan_bus() broke out of the LUN loop when LUN 0 failed.
   Also scsi_periph_qual_not_connected was 2 (reserved) instead of 001b; nobody used it.
2. Uninitialized INQUIRY CDB (device_scan.cpp, scsi_scan_get_inquiry()). It sets opcode/lun/evpd/page_code/
   allocation_length but never clears the CDB; the CCB comes from the object cache. Debug build 2 logged the CDB
   before use: LUN 0 "00 00 00 00 00 00" (the TUR before it had cleared it), every other LUN "cc cc cc cc cc cc".
   SPC-3 reads bytes 3-4 as the allocation length, so QEMU parsed a transfer of 0xccNN bytes > the 96-byte buffer and
   answered VIRTIO_SCSI_S_OVERRUN (hw/scsi/virtio-scsi.c:888-891), mapped to SCSI_DATA_RUN_ERR (0x12): debug build 1
   shows "lun 0:0:1 inquiry found=0 status=0x12" for LUN 1 with a disk there. This bug alone hides LUN 1 even when
   LUN 0 has a disk (stock-scsi0-scsi1.txt). vpd_page_inquiry() in scsi_periph already does memset(cmd, 0, ...).
3. LUN written into CDB byte 1 bits 5-7 of every command (scsi_io.cpp, scsi_async_io(), "as a safe bet"). For SCSI-3+
   those bits are RDPROTECT/WRPROTECT etc.; QEMU scsi-disk rejects READ/WRITE with them set when the device reports
   SCSI version > 2 (hw/scsi/scsi-disk.c:2349, 2380, 3138). With fixes 1+2 the LUN 1 disk was found but every read
   failed ("General system error", mkfs rc 1).

## Fix (commit fbbef303aa, 3 files, +25 -7)
1. scsi_scan_lun() returns B_ENTRY_NOT_FOUND for qualifier 001b + type 1Fh, scsi_scan_bus() keeps scanning the
   target's LUNs for that status. Header constant corrected to 1.
2. memset(cmd, 0, sizeof(*cmd)) before filling in the INQUIRY CDB.
3. Copy the LUN into the CDB only if device->inquiry_data.ansi_version <= 2. Version 0 (unknown) keeps the old
   behaviour: ATAPI, emulated devices (emulation.cpp sets 2, ATADevice.cpp sets 2) and the temporary device during
   the scan (scsi_create_device() zeroes it). AHCI reports 5, QEMU scsi-hd 5.

## Other systems
- Linux scsi_scan.c: scsi_probe_and_add_lun() returns SCSI_SCAN_TARGET_PRESENT for qualifier 1 + type 1Fh (bug 1);
  scsi_add_lun() sets lun_in_cdb only for scsi_level <= SCSI_2 and != SCSI_UNKNOWN (bug 3; Haiku keeps "unknown"
  with the LUN for ATAPI safety). Linux builds INQUIRY in a zeroed buffer (scsi_probe_lun(): memset(scsi_cmd, 0, 6)).
- SPC-4 standard INQUIRY data: qualifier 001b = LUN supported, no device connected. SPC-3+: INQUIRY allocation
  length is 2 bytes (3-4). SBC-3: READ(10) byte 1 bits 5-7 = RDPROTECT.

## Duplicates, 2026-12-17 (bug 1) and 2026-12-18 (bugs 2, 3)
RenkuOS PRs (all states, "scsi" in title: only #777 usb_disk and #955 scsi_periph, unrelated): none touch the scan
or scsi_async_io; #1029/#1202/
#1028 are virtio_pci. RenkuOS main 1bc93cc89c: no change in bus_managers/scsi or scsi_cmds.h since f975fabb3d.
Haiku master (2026-12-18): same INQUIRY code without memset, same unconditional LUN copy in scsi_async_io().
Both lines date from the original bus manager import (1450572a5d, 2004-06-07).
TODO: check air/OS and R5OS for bugs 2 and 3 before the PR (bug 1 was checked there on 2026-12-17).

## Tests, VM 109 (x86_gcc2 hybrid, hrev60072+2732, q35, scsihw virtio-scsi-pci), 2026-12-18
Build: own clone ~/scsi/src at f975fabb3d, jam -q -j2 scsi (kernel add-on, modern gcc), objects deleted before each
variant. One warning in busses.cpp:90 (unused 'res'), also in stock. Proof the change is in the binary (nm -S):
  stock  scsi_scan_lun 0x342, scsi_scan_bus 0xd2, scsi_async_io 0x37d
  fix3   scsi_scan_lun 0x387, scsi_scan_bus 0xc3, scsi_async_io 0x3a5      md5 a1487062dc644608529b6277008ce8a5
Installed as a haiku package with only bus_managers/scsi replaced (pkg.sh), restarted, test-tools/verifyload.sh
VERIFY-OK-loaded before every round. Own snapshot scsi-claude, rolled back and deleted after; 1 GiB test volumes
freed with pvesm free.
| Variant | Disks | Result |
|---|---|---|
| stock | scsi1 (LUN 1) | controller found, no disk (stock-scsi1-only.txt) |
| fix 1 (bug 1 only) | scsi1 | no disk; debug: LUN 1 INQUIRY status 0x12 (fix1-scsi1-only.txt, debug1-scan-log-head.txt) |
| debug 2 (bugs 1+2 + logging) | scsi1 | /dev/disk/scsi/0/0/1 found; LUN 1 byte0 0x00, LUN 2-255 0x7f; stale CDB cc.. |
| fix 1+2 | scsi1 | found, but every read fails ("General system error") |
| fix 3 (final) | scsi1 | found; mkfs bfs, 300 MiB + 2000 small files, md5 equal after remount, checkfs 0/0/0 rc 0 |
| fix 3 | scsi0 + scsi1 | both found; same data test on each: md5 equal, checkfs 0/0/0 rc 0 |
| stock | scsi0 + scsi1 | only 0/0/0 (LUN 0) found and mounts; LUN 1 missing (stock-scsi0-scsi1.txt) |
AHCI boot disk and SATA scratch disk unaffected with fix 3 (boot, 64 MiB read at 266 MB/s).
Scan cost with a target at LUN 0 empty: 256 INQUIRYs on target 0 (max_lun_count 256), all answered at once by QEMU;
targets 1-254 still stop after LUN 0. Boot time not measured separately yet.
Mistake on the way: the first fix-3 data run kept going after mount failed (bad "mounted" check) and wrote to
/mnt/l1 on the boot volume; deleted, and the snapshot rollback undid it anyway. data.sh now stops on any failure.

## To do before a PR
1. x86_64 on VM 108: same rounds (stock scsi1, fix3 scsi1, fix3 scsi0+scsi1, stock scsi0+scsi1), verifyload.
2. Boot time with and without the fix for scsi1-only (256-LUN scan).
3. Check air/OS and R5OS for bugs 2 and 3; check a pre-SCSI-3 or ATAPI path still gets the LUN (code reading).
4. Completeness review (siblings, error paths, 32/64-bit, style), REVIEW.md check, PR.md with revert plan.
   Size: one logical change (devices at LUN > 0), 3 files. Kernel bus manager: high-risk path, expect 2 approvals.
