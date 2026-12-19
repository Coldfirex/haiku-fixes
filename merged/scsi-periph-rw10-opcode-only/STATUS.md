# scsi-periph-rw10-opcode-only

State: merged (RenkuOS PR 1616, merge 59a05abd, 2026-12-19 UTC); submitted 2026-12-18 as RenkuOS/Source#1616 (head 2267f98fa8). Tested on 32-bit (VM 109) and x86_64 (VM 108), reviews done. Branch
scsi-periph-rw10-opcode-only on main 1bc93cc89c, one commit 2267f98fa8 (worktree scratchpad/wt-rw10). Owner: PR
watcher session (47b9bf). Found by the many-disks stability test (TODO "Stability with many disks attached").

## Bug
One READ(10)/WRITE(10) answered with ILLEGAL REQUEST makes scsi_periph use 6 byte commands for that device until the
next boot (io.cpp read_write(), case err_act_invalid_req: rw10_enabled = 0). error_handling.cpp maps every ILLEGAL
REQUEST to err_act_invalid_req, including ASC 21h LBA OUT OF RANGE, which a device returns for a read past its end.
After that, any transfer with offset > 0x200000 sectors (1 GiB at 512 bytes) returns B_BAD_VALUE (io.cpp:268,
"no way to break the 21 bit address limit"); transfers that start below and end above still use READ(10).
Reproduced on VM 109, stock hrev60072+2732, 3 GiB virtio-scsi disk (LUN 0):
  fresh boot: dd 1 MiB at 2000 MiB -> 1048576 bytes
  dd 1 MiB at 3072 MiB (past the end) -> 0 bytes
  dd 1 MiB at 2000 MiB again -> 0 bytes (and every read past 1 GiB until reboot)
In the many-disks test the past-end read was my own size check; any tool reading a raw device past its end does the
same (raw devices pass such reads to the device; AHCI answered them with ATA ABRT). Effect on a 3 GiB BFS volume:
"could not read block 524289: Invalid Argument", mkdir failed with "General system error", unmount hung (VM reset).
AHCI disks were not affected (their past-end answer does not end in err_act_invalid_req).

## Fix (commit 2267f98fa8, io.cpp, +21 -3)
Fall back to 6 byte commands only when the sense data says INVALID COMMAND OPERATION CODE (ASC/ASCQ 20h/00h,
SCSIS_ASC_INV_OPCODE); any other illegal request fails that transfer only. New helper is_invalid_opcode() checks
SCSI_AUTOSNS_VALID and that the sense data reaches ascq before reading it.

## Other systems
Linux drivers/scsi/scsi_lib.c scsi_io_completion_action(): ILLEGAL_REQUEST clears use_10_for_rw only if
sshdr.sense_code == INVALID_COMMAND_OP_CODE and the command was READ_10/WRITE_10 (its comment names the read past the
end case). SPC: ASC 20h = invalid command operation code, 21h = LBA out of range.

## Duplicates, 2026-12-18
RenkuOS PRs (scsi_periph, rw10, READ(10)): none. Haiku master, air/OS master, R5OS main: same code.

## Tests, VM 109 (x86_gcc2), 2026-12-18
Built in own clone ~/rw at 1bc93cc89c (jam scsi_periph, objects deleted, no warnings). nm -S read_write: stock 0x4b2,
fix 0x4ca. md5 fix 32652f4fbb51d082ebe1dcb9eb77b79b, installed as a haiku package with only scsi_periph replaced,
verifyload VERIFY-OK-loaded. With the fix (evidence-109/fix-read-past-end.txt): read at 2000 MiB ok, read past the end
0 bytes, read at 2000 MiB again ok; mkfs bfs on the 3 GiB disk, mkdir ok, 2.5 GiB file md5 equal after remount,
checkfs 0/0/0, unmount ok.

## Tests, VM 108 (x86_64), 2026-12-18
Own snapshot rw-claude, one extra 3 GiB virtio-scsi disk (scsi0 = /dev/disk/scsi/0/0/0); rolled back, deleted, volume
freed afterwards. Built in own clone ~/rw at 1bc93cc89c, both 0 warnings; nm -S read_write stock 0x45b, fix 0x47b.
Fix md5 c884425f4cb8cd18845e7bf2bdba88fa, haiku package 9412 with only scsi_periph replaced, verifyload
VERIFY-OK-loaded. Script evidence-108/test.sh.
- Stock (evidence-108/stock-read-past-end.txt): read at 2000 MiB ok; read past the end 0 bytes; then the reads at
  2000 MiB and 1100 MiB both return 0 bytes. Reproduced.
- Fix (evidence-108/fix-read-past-end.txt): read past the end 0 bytes, reads at 2000 and 1100 MiB still ok; mkfs bfs,
  past-end read, mkdir ok; 2.5 GiB file md5 equal after remount; checkfs -c 0/0/0 rc 0; unmount rc 0.
- AHCI 4 GiB disk with the fix: read at 3000 MiB ok, past the end 0 bytes, 3000 MiB again ok (unchanged path).


## Completeness review, 2026-12-18 (commit 2267f98fa8)
- Siblings: err_act_invalid_req comes only from check_sense() (error_handling.cpp:155, sense key ILLEGAL REQUEST), which
  already requires SCSI_AUTOSNS_VALID and sense data up to add_sense_length; the helper checks both again for ascq.
  rw10_enabled is only read and cleared in io.cpp (set in device.cpp:83). No other user of the fallback.
- Callers of read_write(): periph_read_write() (scsi_cd test_capacity(), which reads near the end on purpose and
  reads request->sense itself afterwards; unchanged, and it no longer loses READ(10)) and periph_io() (all disk I/O).
- Controllers that emulate SCSI: the ATA bus manager answers unknown opcodes with 20h/00h (ATADevice.cpp:257, 370) and
  too large sector counts with 24h (INVALID FIELD IN CDB): before, that disabled READ(10) and the 6 byte retry could
  not do better; now the transfer just fails. AHCI aborts unsupported opcodes with SCSI_REQ_ABORTED (no sense), not
  affected. A device that answers an unknown READ(10) with something other than 20h/00h no longer falls back: in PR
  "Known limits"; Linux has the same rule.
- Error paths: no allocation, lock or new return; the retry path unchanged. 32/64-bit: sense_resid is uchar, int
  arithmetic as in check_sense(); tested on both. Style: tabs, all lines within 80 columns, comments checked.

## REVIEW.md check, 2026-12-18 (PlanAndGovernance REVIEW.md as of today)
§1: Signed-off-by yes; Assisted-by in PR text; no ported code (Linux behaviour described, not copied); "How this was
tested" with the reproduction and after-fix checks on both arches; summary written. §2: 1 file, +21 -3. §3 class:
driver / bus module (generic/scsi_periph) -> 1 area reviewer; real hardware asked: none here goes through scsi_periph
(the laptop has NVMe and a usb_disk drive), so QEMU only, said in the PR; hardware named: virtio-scsi-pci 1af4:1004.
§4: generic/ is not on the list; no headers change. Revert plan in PR.md. §9: error paths, locks, lifetimes, widths:
nothing new; data safety: a failed transfer still fails, later ones work.
