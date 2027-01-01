# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| tcp-connect-send-queue-full | [2682](https://github.com/RenkuOS/Source/pull/2682) | tcp: retry the first SYN when it could not be queued | connect() failed with ENOBUFS when many connections started at once over Wi-Fi |
| network-time-tab-fixes | [2684](https://github.com/RenkuOS/Source/pull/2684) | Time: fix Stop, Revert and the default server of the network time | Stop leaked a socket, Revert without a settings file emptied the server list, 32-bit lost the fraction of a second |
| activitymonitor-audit-fixes | [2705](https://github.com/RenkuOS/Source/pull/2705) to [2709](https://github.com/RenkuOS/Source/pull/2709) | ActivityMonitor: five independent fixes | mixed up graph data, leaks, absurd network rates, modal settings window, lost settings |
| time-zone-tab-fixes | [2671](https://github.com/RenkuOS/Source/pull/2671) | Time: keep the selected time zone and let Revert restore the old one | merge #2667 first; selection jumped back in GMT mode, Revert could not restore GMT |
| time-prefs-clock-fixes | [2667](https://github.com/RenkuOS/Source/pull/2667) | Time: don't set a wrong time on Revert, February 29 and the minute hand | Revert was off by the zone offset, Feb 29 + another year set 1970 |
| unittester-exit-status | [2622](https://github.com/RenkuOS/Source/pull/2622) | UnitTester: Report failed tests in the exit status | exit status was always 0; a test add-on that failed to load was reported as OK or crashed |
| fs-test-scripts-device | [2623](https://github.com/RenkuOS/Source/pull/2623) | tests: FAT and ext2 scripts: take the device as an argument | formatted a fixed disk without asking; printed PASSED when fsx failed |
| copyright-2027 | [2613](https://github.com/RenkuOS/Source/pull/2613) | Copyright year bump to 2027 | 20 texts still named 2026 as the last year |
| iwx-firmware-retry | [2594](https://github.com/RenkuOS/Source/pull/2594) | iaxwifi200: make the firmware start reliably after a quick restart | no Wi-Fi link after the card was switched off and on quickly (AX210) |
| net-server-saved-networks | [2568](https://github.com/RenkuOS/Source/pull/2568) | net_server: join the networks listed for an interface | wireless networks listed for an interface in the settings file were never joined |
| xhci-direct-trb | [2589](https://github.com/RenkuOS/Source/pull/2589) | xhci: put single-TRB transfers directly on the ring | ready for review since 2026-12-31, on top of #2393 (merged) |
| bfs-journal-ioerror | [1962](https://github.com/RenkuOS/Source/pull/1962) | bfs: fail fsync() and short log writes after a journal failure (follow-up to #1855) | after #1855 a failed journal still returned success from fsync(), a log write that stopped partway counted as written (stale blocks replayed), and "no space in log after sync" still panicked; stacked on #1855 + #1718 |
