# scsi-scan-lun0-not-connected

State: WRITTEN 2026-12-17, not built, not tested, not submitted. Branch scsi-scan-lun0-not-connected on main
f975fabb3d, one commit 9e7ad92241 (worktree scratchpad/wt-scsi). Owner: PR watcher session (47b9bf), TODO item
"virtio-scsi: disks on the Proxmox virtio-scsi controller are not found" (claimed 2026-12-17 20:45, COORDINATION.md).

## Bug
A disk attached to a Proxmox VM as scsi1 on a virtio-scsi-pci controller never shows up (VM 108, 2026-12-14; TODO).
- Proxmox attaches every disk of a virtio-scsi-pci controller as target 0, LUN = disk index
  (/usr/share/perl5/PVE/QemuServer/DriveDevice.pm:105: "channel=0,scsi-id=0,lun=$drive->{index}"; lsi/pvscsi use
  scsi-id=$unit instead). With only scsi1, target 0 has a disk at LUN 1 and none at LUN 0.
- QEMU answers commands for LUN 0 of such a target with its target emulation (hw/scsi/scsi-bus.c,
  scsi_target_send_command(), scsi_target_emulate_inquiry()): TEST UNIT READY returns GOOD, INQUIRY returns byte 0 =
  TYPE_NOT_PRESENT | TYPE_INACTIVE = 0x3f, i.e. peripheral qualifier 001b, device type 1Fh.
- RenkuOS scsi_scan_lun() (bus_managers/scsi/device_scan.cpp) only accepts qualifier 0, returns B_NAME_NOT_FOUND, and
  scsi_scan_bus() breaks out of the LUN loop when LUN 0 fails ("if there is no device at lun 0, there's probably no
  device at all"). LUN 1 is never probed.
- Also: headers/private/drivers/scsi_cmds.h had scsi_periph_qual_not_connected = 2; SPC says 001b = not connected,
  010b reserved. No user of the constant anywhere in the tree.
- The virtio_scsi driver itself encodes LUNs correctly (VirtioSCSIRequest.cpp: lun[2] = 0x40, lun[3] = lun, < 256),
  and registers max_lun + 1 as SCSI_DEVICE_MAX_LUN_COUNT (capped at 256 by busses.cpp).

## Fix
scsi_scan_lun() returns B_ENTRY_NOT_FOUND when INQUIRY says qualifier 001b + type 1Fh; scsi_scan_bus() keeps scanning
the target's other LUNs for that status. Header constant corrected to 1.
Effect elsewhere: only targets whose LUN 0 gives exactly that answer are scanned further; any other failure still stops
the target as before. On a target with a disk at LUN 0 all LUNs were already scanned.

## Other systems
- Linux drivers/scsi/scsi_scan.c, scsi_probe_and_add_lun(): qualifier 1 (or the pdt_1f_for_no_lun quirk) with type 1Fh
  -> SCSI_SCAN_TARGET_PRESENT, no device added, target scan goes on (REPORT LUNS / sequential).
- SPC-4, standard INQUIRY data: peripheral qualifier 001b = the device server supports a device on this LUN but none is
  connected; 011b = not capable.

## Duplicates, 2026-12-17
RenkuOS PRs ("virtio scsi", "device_scan"): none touch the scan; #1029/#1202/#1028 are virtio_pci. RenkuOS main, Haiku
master, air/OS (airos-works/haiku master) and R5OS (r5-operating-system/r5os main, haiku/ subdir) all have the same
loop, unchanged since a0f124211a / 21f7dc3d40 (2013).

## To do before a PR
1. Build the scsi bus manager on VM 108 (x86_64) and VM 109 (x86_gcc2 + x86 secondary), prove the change is in the
   binary (nm/strings) and loaded (test-tools/verifyload.sh).
2. Test, own snapshot each VM, booked in COORDINATION.md: add a small scsi1 disk via qm set (virtio-scsi-pci);
   stock: not found (record syslog/listdev/mountvolume -lh); with the fix: found, initialize BFS, write/read checksums,
   checkfs. Also scsi0 + scsi1 (LUN 0 and 1) and an empty controller: no change, no long scan delay (boot time).
   Remove the disk (pvesm free), roll back, delete the snapshot.
3. Completeness review (siblings, error paths, 32/64-bit, style), REVIEW.md check, PR.md with revert plan.
