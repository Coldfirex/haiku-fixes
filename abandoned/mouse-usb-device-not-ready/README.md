# mouse-usb-device-not-ready (abandoned)

Patch kept as a record only. See `STATUS` for why it is wrong.

Original idea: snooze 10 ms and retry the MS_READ ioctl on
B_DEV_NOT_READY instead of letting the mouse watcher exit.
