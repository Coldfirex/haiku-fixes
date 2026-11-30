# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: usb_disk: support USB DVD and CD drives (short data stage, raw command, READ CD)

Target: RenkuOS/Source `main`. Three commits, in this order:

1. `usb_disk: read the CSW after a short data stage`
2. `usb_disk: implement B_RAW_DEVICE_COMMAND` (needs 1 only for the empty-drive fix)
3. `usb_disk: implement B_SCSI_READ_CD` (needs 2)

The commits are one logical change: make an optical drive behind `usb_disk` usable.
276 changed lines, one file plus two small headers, all under
`src/add-ons/kernel/drivers/disk/usb/usb_disk/`.

## Summary

Three separate fixes to get a USB DVD drive working with DVDs and audio CDs. DVDs play correctly in VLC. Audio CDs play through but are a bit glitchy (I think this is a deeper xHCI issue).

- `usb-disk-short-data-stage`: a fix to stop the endpoint wedging when a drive returns less data than asked for.
- `usb-disk-raw-command`: adds the `B_RAW_DEVICE_COMMAND` ioctl that DVD playback needs.
- `usb-disk-read-cd`: adds `B_SCSI_READ_CD` so audio CDs now work. I suspect I have some drive read errors which might be hardware related, but not confirmed yet.

All tested with an HL-DT-ST DVDRAM GP65NB60 PF00 on a Dell XPS 15 9650.

## What and why

A USB DVD writer would not mount or play discs.

- A command that ends its data stage with a short packet was treated as a transport
  failure (reset, retries), which wedged the endpoint when a disc was inserted.
- `B_RAW_DEVICE_COMMAND` was not handled, so libdvdcss could not read the copyright
  information and CSS DVDs would not play.
- `B_SCSI_READ_CD` was not handled, so the cdda file system could mount an audio CD but
  every track read failed with "Not a tty".

## Hardware

- Drive: HL-DT-ST DVDRAM GP65NB60, behind a MediaTek USB bridge, USB ID 0e8d:1887
- Host: Dell XPS 15 9650, Intel xHCI, PCI ID 8086:a12f
- Also checked: a Seagate BUP Slim USB drive (bfs volume)
- Built on RenkuOS main at c789852c, x86_64

## How this was tested

- Empty drive: READ DVD STRUCTURE returns CHECK CONDITION 2/3A/01 with no reset or xHCI
  stall (unpatched, the endpoint wedged).
- Two CSS video DVDs (region 1, and regions 1 and 4): menu, playback, skipping forward and
  backward in VLC through libdvdnav/libdvdcss.
- Raw read of the first 16 MiB of a video DVD twice: identical, no new read errors.
- USB drive: 32 MiB written, synced and compared with cmp; unmount, unplug and replug
  remounts it.
- Two audio CDs: both mount, tracks play in VLC and copy with cp, no unhandled ioctl.
- Test programs used for the above: `rawcmd_test`, `cdspeed`, `cdread_test`
  (not part of this change).
- Not tested: a data CD/DVD (no disc available), a second drive model, 32-bit builds.

## Known limitations

- Tested with a separate local workaround that caps optical transfers at 64 KiB. Without
  it, reads of about 410 KB trigger xHCI "Babble detected" stalls on this machine and DVD
  playback pauses for long stretches. The cause is not found and may be in the xHCI
  driver, so the workaround is not part of this change.
- On this drive about 1 audio read in 1000 frames fails with 3/11/00 (unrecovered read
  error), at different frames each run, on two discs, at any speed or read size. The
  raw-command path shows the same, so it is not the driver. The cdda file system retries
  those reads, so rips are not guaranteed bit-exact.
- Only bulk-only devices are handled by the new ioctls; UFI devices return
  `B_DEV_INVALID_IOCTL`. The raw command ignores `timeout`.
- Reviewed by reading for 32-bit and gcc 2.95 (`STATIC_ASSERT`, no `static_assert`), but
  not built for x86_gcc2h locally; CI will build it.
