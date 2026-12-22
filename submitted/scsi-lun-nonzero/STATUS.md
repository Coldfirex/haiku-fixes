# scsi-lun-nonzero (was scsi-scan-lun0-not-connected)

State: SUBMITTED as #1613 on 2026-12-18 (head 03667e904c on f975fabb3d). 32-bit (VM 109) and x86_64 (VM 108) TESTED 2026-12-18. Branch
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
air/OS (airos-works/haiku master) and R5OS (r5os main, haiku/) checked 2026-12-18: same code for all three bugs.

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
targets 1-254 still stop after LUN 0. Boot time: see the VM 108 section.
Mistake on the way: the first fix-3 data run kept going after mount failed (bad "mounted" check) and wrote to
/mnt/l1 on the boot volume; deleted, and the snapshot rollback undid it anyway. data.sh now stops on any failure.

## Tests, VM 108 (x86_64, hrev60072+2732, q35, scsihw virtio-scsi-pci, plus the nvme test disk), 2026-12-18
Same method (evidence-108/): own clone at f975fabb3d, objects deleted per variant, stock + fix3 only. One warning,
busses.cpp:90, also in stock. nm -S:
  stock  scsi_scan_lun 0x30a, scsi_scan_bus 0xb3, scsi_async_io 0x34f   md5 7d6c152c3358896764d578a4c373093c
  fix3   scsi_scan_lun 0x352, scsi_scan_bus 0xbe, scsi_async_io 0x377   md5 be3efff64aa32281371c71cad33a7df1
verifyload VERIFY-OK-loaded before each fix round. Own snapshot scsi-claude, rolled back and deleted; volumes freed.
| Variant | Disks | Result | Cold boot to ssh |
|---|---|---|---|
| stock | scsi1 | controller found, no disk | 19 s |
| fix 3 | scsi1 | found; data test: md5 equal after remount, checkfs 0/0/0 rc 0 | 18 s |
| fix 3 | scsi0 + scsi1 | both found, data test passes on each | 18 s |
| stock | scsi0 + scsi1 | only LUN 0 found (mounts, 2001 files); LUN 1 missing | 18 s |
With fix 3, SATA scratch (567 MB/s) and NVMe test disk (953 MB/s) read normally. The 256-LUN scan costs no
measurable boot time (boottime.sh: qm start until ssh answers, 2 s polling).


## Completeness review, 2026-12-18 (commit 03667e904c = fbbef303aa + one comment line reworded; tested binaries unchanged)
- Siblings: every other INQUIRY/CDB builder (scsi_periph io.cpp, removable.cpp, sync.cpp, block.cpp; scsi_cd) clears the
  CDB first; only the scan's did not. devices.cpp REQUEST SENSE clears it. emulation.cpp copies cmd->lun from the
  original CDB (unchanged).
- LUN copy (bug 3): who has which version: ATADevice.cpp 2, emulation.cpp 2, AHCI ATA disks 5 (always LUN 0), ATAPI
  real INQUIRY usually 0, temporary scan device 0 (scsi_create_device() memsets). So only SCSI-3+ devices change, and
  at LUN 0 the bits were zeros already because the peripheral drivers clear the CDB. B_RAW_DEVICE_COMMAND (io.cpp:183
  copies the user CDB) now keeps the caller's bits 5-7 for SCSI-3+ devices (Linux does the same); in PR "Known limits".
- Error paths: no new allocation, lock or early return; scsi_scan_lun() frees the CCB and puts the device before both
  returns as before.
- 32/64-bit: no width changes; tested on both. Style: tabs, no line over 80 columns, comments checked.
- Callers: scsi_scan_lun() only from scsi_scan_bus(); B_ENTRY_NOT_FOUND only acted on for lun == 0.

## REVIEW.md check, 2026-12-18
§1: Signed-off-by yes; Assisted-by in PR text; no ported code (Linux behaviour described, not copied); "How this was
tested" with the reproduction and after-fix checks; summary written. §2: 3 files, +25 -7, under 400. §3 class: driver /
bus module (src/add-ons/kernel/bus_managers/scsi) -> 1 area reviewer; hardware named: QEMU virtio-scsi-pci 1af4:1004.
§4: bus_managers is not on the list (busses/** is); no headers/os change (scsi_cmds.h is private). Revert plan in PR.md.
§9: error paths, locks, teardown, lifetimes, widths: nothing new. Both Tier 1 arches tested.


## Upstream, noted 2026-12-20
Haiku merged ce17eedf6b (Jerome Duval, 2026-12-18, reviewed by waddlesplash) "scsi: fix drives not detected on virtio-scsi, for
non-zero luns", made from this PR (credits "problems also noticed by Coldfirex"). Same changes except #1613 also requires device
type 1Fh for "target present". User: keep #1613 as it is.

## 2026-12-22: review by 12akakor

12akakor: "Approve after one trailer fix" (issuecomment-7939008255). Fixed: head 5f8582f425 replaces the Co-Authored-By line with "Assisted-by: Claude Opus 5.5"; message only, same tree, author and date as 03667e904c (force-pushed with a lease). Non-blocking, answered on the PR (issuecomment-7939940327): one boot on a real machine with a SATA disk (promised, still to do), and the REQUEST SENSE CDB LUN for SCSI-3+ in scsi_create_autosense_request() as a follow-up.
