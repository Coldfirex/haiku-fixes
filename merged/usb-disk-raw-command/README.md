usb_disk: B_RAW_DEVICE_COMMAND

usb_disk answers ioctl 10102 with "unhandled", so libdvdcss cannot check
copyright or authenticate and a pressed DVD will not play. This adds the
ioctl for bulk-only devices, like scsi_periph has.

Independent of usb-disk-short-data-stage. Test this one first.
Tester: make && ./rawcmd_test /dev/disk/usb/0/0/raw
