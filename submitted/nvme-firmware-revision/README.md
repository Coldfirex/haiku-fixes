nvme_disk: report the firmware revision (B_GET_DEVICE_FIRMWARE_REVISION); driveinfo shows it

There was no way to see which firmware an NVMe drive runs short of booting
another OS, and quirks and fixes often depend on it.

1. Drivers.h: B_GET_DEVICE_FIRMWARE_REVISION (appended after
   B_GET_DEVICE_SERIAL_NUMBER, so no existing value changes). libnvme's
   nvme_ctrlr_stat() returns the revision trimmed and terminated, like the
   serial and model numbers; nvme_disk answers the ioctl and logs the revision
   at attach.
2. driveinfo prints name, serial number and firmware revision first; a driver
   that does not support one of them just leaves its line out.

Test:
- VM 108 (QEMU NVMe): syslog "firmware revision: 11.1.3"; driveinfo on the
  NVMe disk prints name, serial and firmware revision; on the SCSI boot disk
  (driver supports none of them) it prints no identity lines.
- Laptop, SK hynix PC300 1TB: syslog "firmware revision: 20005A00". driveinfo
  was not run while the test driver was installed (the copy had lost its
  execute bit).
Stock driver restored on both afterwards.

32-bit: driveinfo with the new Drivers.h builds with gcc 2.95 (VM 109,
x86_gcc2 primary arch), no warnings in driveinfo.c, and runs (the SCSI boot
disk reports none of the three strings, so no identity lines). nvme_disk does
not build on x86 at all (stock included).
