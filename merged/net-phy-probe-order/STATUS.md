state: merged (RenkuOS PR 2426, merge 9975f30e, 2026-12-30 UTC), branch net-phy-probe-order

## FreeBSD network layer: generic PHY driver always wins (claimed 2026-12-29)
Owner HP iLO session, branch net-phy-probe-order. __haiku_probe_drivers() (freebsd_network/device.c) keeps the highest probe
result since 368d09fdac (2025-09-09), but compat/sys/bus.h numbers them lowest = best, so ukphy beats the chip's own PHY
driver in every glue.c that lists both. Seen on a DL380 G6 (BCM5709C, bce PR #2053): all 4 ports attach ukphy instead of brgphy.
The port once linked at 10 Mb/s, but this bug is not the cause: a control run with ukphy links at 1000 Mb/s. LOW_PRIORITY (10) must also move after DEFAULT (20).
Same code in haiku/haiku, AirOS and R5OS (checked 2026-12-29).
**Draft PR #2426 since 2026-12-29.** Lowest result wins again, LOW_PRIORITY is 40. DL380 G6: with it all 4 ports attach brgphy. Only
PHY choices change; the 3C905C gets xlphy (before 368d09fdac: bmtphy), as in FreeBSD. Reviewed, no blockers.
32 bit (2026-12-29, emulated machine, x86_gcc2h): QEMU's tulip PHY (OUI 0x782000) is in no specific driver's list, so ukphy is right there.
With a test-only edit that lets acphy take it, main still picks ukphy and the fix picks acphy. pcnet (le) passes before and after.
QEMU's tulip card has transmit watchdog timeouts with and without the fix, so not caused by this bug; not looked into.
**#2426 ready for review since 2026-12-29** (/code-review: nothing found).

