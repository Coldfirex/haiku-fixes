nvme_disk: add a quirk to keep APST off; set it for the SK hynix PC300 (1c5c:1285)

With Autonomous Power State Transitions on, the SK hynix PC300 1TB in the test
laptop (Dell XPS 15 9560) stops answering after heavy writes: no completion and
no interrupt (KDL: interrupt count frozen), the driver falls back to polling and
waits forever, and the system hangs on disk I/O. The driver's APST table sends
the drive to PS4 after 100 ms idle. Linux disables APST on several SK hynix
models for the same reason (NVME_QUIRK_NO_APST).

Adds NVME_QUIRK_NO_APST (0x10) and a quirk table entry for 1c5c:1285; with the
quirk, nvme_disk sets the APST feature with enable = 0 (the table is still set,
harmlessly).

Test (laptop, 1 GB write + package build per cycle; before ~50% of cycles hung):
- APST forced off (test driver): 10/10 cycles clean.
- this quirk build: matched the drive ("apst disabled for this controller
  (quirk)" in syslog), 3/3 cycles clean.
Not covered: an APST-on control run in the same session; other SK hynix models.
