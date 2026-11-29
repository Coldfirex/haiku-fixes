# usb_disk: B_RAW_DEVICE_COMMAND

Handle ioctl 10102 so libdvdcss can talk to a USB DVD drive (copyright
check, CSS auth). Applies on its own; does not need usb-disk-short-data-stage.

Symptom: DVD movie mounts, VLC/libdvdcss cannot play it; syslog shows
`usb_disk: unhandled ioctl 10102` and libdvdcss says
"could not get copyright information".

Tester: `make && ./rawcmd_test /dev/disk/usb/0/0/raw`

UFI devices untouched, `timeout` ignored, transfers capped at 256 KiB.
Overlay: `~/config/non-packaged/add-ons/kernel/drivers/disk/usb_disk`
(path inferred; confirm it loaded). Steps follow GUEST-WORKFLOW.md.
