<!-- POSTED 2026-12-18 as #1678, branch nvme-lost-completion-main c51c50239d. -->
# nvme_disk: keep ASPM off on the SK hynix PC300, and read a register before giving up on an interrupt

The SK hynix PC300 NVMe drive of a Dell XPS 15 9560 sometimes stops answering after a few idle seconds. Under RenkuOS this shows as 30 s stalls ("timed out waiting for interrupt", polling mode, controller reset), and sometimes as a hang that no reset brings back: every later read fails with "Device not accessible" until the machine is switched off. Two commits:

1. **Read a register before giving up on an interrupt.** In the milder case the drive has finished the command, but its completion doesn't reach memory until a register of the controller is read. Logged once with a test driver: no completion after 5 s, none after 10 ms more of polling, then one read of CSTS, and 0.24 ms later the completion was there. `await_status()` now reads CSTS when the wait for an interrupt times out, and after each wait in polling mode.
2. **Add the quirk `NVME_QUIRK_NO_ASPM` for this drive.** The laptop's firmware switches on ASPM L1 and clock power management for the drive (link control 0x142). With this quirk, the driver switches both off on the drive's side of the link when it starts. The drive already has `NVME_QUIRK_NO_APST` (#956).

## Found by / Standard / Other systems

Found with a write test on the laptop that pauses for 3 seconds before each step. Why the drive misbehaves in a low-power link state isn't known; the firmware's settings are allowed by the PCIe specification, so this is a per-device quirk and not a general change.

Linux has no quirk for this drive. It handles drives like this with quirks too: `NVME_QUIRK_NO_APST` for an SK hynix BC901 (linux-nvme, "controller is down; will reset", November 2025), and a PCI quirk that switches ASPM L1 off for the Sandisk SN740. There a maintainer noted that the nvme driver doesn't control ASPM and that it takes a PCI quirk. RenkuOS has no table of PCI quirks for ASPM, so this one lives in nvme_disk. Linux's `nvme_timeout()` also reads CSTS and polls the queue before it aborts a command or resets the controller.

Haiku has the same code, without either change. Neither AirOS nor R5OS changes ASPM for NVMe.

## Revert plan

Two independent commits in `src/add-ons/kernel/drivers/disk/nvme/`: `git revert` either or both. Reverting the quirk only brings back the stalls on this one drive.

## How this was tested

Dell XPS 15 9560 laptop (x86_64) with an SK hynix PC300 NVMe drive (PCI 1c5c:1285), nightly hrev60072+2914 package with only nvme_disk changed. The test writes and syncs files with a 3 s pause before each step, about 39 steps a pass; the syslog is counted for interrupt timeouts and resets.

| nvme_disk | passes | stalls or hangs |
|---|---|---|
| main (ASPM as the firmware leaves it) | about 25 | 3 stalls, plus hangs on 2 other days |
| commit 1 only | 3 | 1 hang (no reset helped) |
| ASPM off (test build) | 26 | 0 |
| both commits, on main with #1513 | 15 (5 restarts × 3) | 0 |

- Every start with the quirk logs "PCIe link power saving disabled for this controller (quirk, link control was 0x142)".
- The hang with commit 1 alone shows that commit 1 doesn't help in the severe case; the quirk is what prevents it.
- Heavy writes with the final driver: 8 more boots of a write benchmark on the laptop, no "timed out" line.
- QEMU NVMe (no quirk applies there, so this checks that nothing changes for other drives): a fresh BFS, 6 parallel copies of a 512 MiB file, sync, remount, compare, 2 rounds; base and fixed driver alike, no copy different, `checkfs -c` clean, no timeout or reset in the syslog.
  - x86_64: 16 s / 14 s before, 14 s / 14 s after.
  - x86_gcc2: 16 s / 15 s before, 15 s / 16 s after.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
