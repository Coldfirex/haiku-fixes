usb_disk: implement B_SCSI_READ_CD

Audio CD volume mounts and lists its .wav tracks (TOC works via the raw
command patch), but copying a track fails with "Not a tty": cdda reads
frames with B_SCSI_READ_CD and usb_disk does not handle it. Sends READ CD
(0xbe) for CD-DA, same math as scsi_cd.

Apply after usb-disk-raw-command. Test: cp a track off the Audio CD volume
and cmp two copies.
