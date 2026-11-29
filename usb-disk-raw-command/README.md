# usb_disk: short data stage + B_RAW_DEVICE_COMMAND

Two patches, apply in order:

1. `0001-...short-data-stage.patch`  read the CSW after a short or refused
   data stage instead of reset recovery + retry.
2. `0002-...B_RAW_DEVICE_COMMAND.patch`  handle ioctl 10102 so libdvdcss can
   talk to a USB DVD drive (copyright check, CSS auth).

Symptom: DVD movie mounts, VLC/libdvdcss cannot play it; syslog shows
`usb_disk: unhandled ioctl 10102` and libdvdcss says
"could not get copyright information".

Tester: `make && ./rawcmd_test /dev/disk/usb/0/0/raw`

Drafted without a build. UFI devices untouched, `timeout` ignored,
transfers capped at 256 KiB. The Stall/Babble/CSW loop seen in the syslog
is not known to be fixed by these.

Build, overlay and test steps follow GUEST-WORKFLOW.md (module is
`usb_disk`, overlay `~/config/non-packaged/add-ons/kernel/drivers/disk/usb_disk`).
