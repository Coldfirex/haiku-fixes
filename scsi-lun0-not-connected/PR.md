<!-- DUPLICATE OF #1613, DO NOT POST. DRAFT 2026-12-20, not posted. Branch scsi-lun0-not-connected: 8c9bc994ca on main 5e6e94a9e7. Rows filled (t191, t193, t194). -->
scsi: fix drives not detected on virtio-scsi, for non-zero luns

A cherry-pick of Haiku ce17eedf6b by Jérôme Duval (Haiku #17059), unchanged.

A disk that sits at LUN 1 or higher of a SCSI target with nothing at LUN 0 is never found. This is the normal case on Proxmox with the virtio-scsi controller: Proxmox puts disk `scsiN` at target 0, LUN N, so a VM with only `scsi1` (or with `scsi0` removed) has an empty LUN 0, and RenkuOS sees no disk. The bus scan stopped at the first LUN that did not report a connected device.

With this change:
- `scsi_periph_qual_not_connected` has the value SPC-4 gives "a logical unit is not connected but the target is there" (001b; it was 2).
- An INQUIRY answer with that qualifier at LUN 0 no longer ends the scan of the target; the scan goes on to the other LUNs. A target that does not answer at all is still skipped.
- The INQUIRY CDB is cleared before use, and the LUN goes into the CDB only for SCSI-2 and older devices (SPC-3 and later reserve those bits). ATAPI devices keep it: their INQUIRY data is reported as version 2.

Three lines of the change are longer than 80 columns (87-91); they are kept as upstream wrote them, so that the cherry-pick stays exact. I can wrap them if preferred.

## Found by / Standard / Other systems

- **Found by:** test VMs on Proxmox: a scratch disk moved from AHCI to virtio-scsi (`scsi1`) disappeared on both x86 gcc2 and x86_64; `listdev` showed the virtio-scsi controller, but no disk.
- **Standard:** SPC-4, standard INQUIRY data, PERIPHERAL QUALIFIER: 000b connected, 001b not connected (the target supports a logical unit there), 011b no logical unit possible.
- **Other systems:** Linux asks LUN 0 for REPORT LUNS and scans the LUNs it lists, so a disk at LUN 1 is found with LUN 0 empty. Haiku has this commit; the AirOS and R5OS forks do not (their `device_scan.cpp` still stops at LUN 0).

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. Disks at LUN 1+ with an empty LUN 0 are then not found again.

## How this was tested

The SCSI bus manager was built from main 76688df9fd with and without this commit (x86 gcc2 on the VM, x86_64 on a separate build VM) and installed with the kernel from the same tree; the md5 of the loaded module was checked after each restart. The scratch disk (4 GiB) was moved between the AHCI controller (`sata0`) and the virtio-scsi controller as `scsi1` (target 0, LUN 1, LUN 0 empty). The I/O check: mkfs (BFS), two 256 MiB files of random data, unmount and mount, md5 of both, `checkfs -c`. The boot disk is on IDE/AHCI in both VMs and booted with each variant.

| | without this change | with this change |
|---|---|---|
| x86 gcc2 VM, disk at LUN 1 | not found | found as `/dev/disk/scsi/0/0/1/raw`; I/O check: md5 same, `checkfs` exit 0 |
| x86 gcc2 VM, disk on AHCI | found | found; I/O check: md5 same, `checkfs` exit 0 |
| x86_64 VM, disk at LUN 1 | not found | found as `/dev/disk/scsi/0/0/1/raw`; I/O check: md5 same, `checkfs` exit 0 |
| x86_64 VM, disk on AHCI | found | found; I/O check: md5 same, `checkfs` exit 0 |

The I/O check on virtio-scsi ran with `scsi_periph` from main (2267f98fa8); with the older one a read past the end of the disk switches it to 6 byte commands, which cannot address more than 1 GiB.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
