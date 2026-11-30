usb_disk: read the CSW after a short data stage

If a device ends the data stage early or refuses it, read the CSW
instead of reset recovery and four retries.

Independent of usb-disk-raw-command. Test second. No tester: confirm a
data disc and a USB stick still read.
