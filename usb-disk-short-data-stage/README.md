# usb_disk: read the CSW after a short data stage

When a device ends the bulk data stage early with a short packet (or refuses
it), read the CSW instead of doing reset recovery and retrying four times.

Applies on its own; does not need usb-disk-raw-command.
No tester. Check: syslog Stall/Babble/CSW loop does not get worse, a mounted
data disc and a USB stick still read normally.
