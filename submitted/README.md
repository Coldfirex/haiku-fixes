# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| iwx-firmware-retry | [2594](https://github.com/RenkuOS/Source/pull/2594) | iaxwifi200: make the firmware start reliably after a quick restart | no Wi-Fi link after the card was switched off and on quickly (AX210) |
| dhcp-deleted-address | [2591](https://github.com/RenkuOS/Source/pull/2591) | net_server: DHCP: work again after the address was deleted | no DHCP address until a restart after the address was deleted by hand |
| net-server-saved-networks | [2568](https://github.com/RenkuOS/Source/pull/2568) | net_server: join the networks listed for an interface | wireless networks listed for an interface in the settings file were never joined |
| network-prefs-hostname | [2561](https://github.com/RenkuOS/Source/pull/2561) | Network preferences: check the hostname, and support Revert | any text was saved as the hostname, errors were not reported, and Revert did nothing |
| network-prefs-revert | [2529](https://github.com/RenkuOS/Source/pull/2529) | Network preferences: keep the settings of services that are turned off | turning a service off and on, or Revert, replaced its port and arguments by the defaults |
| network-prefs-names | [2479](https://github.com/RenkuOS/Source/pull/2479) | Network preferences: keep copies of names that are freed | the VPN entries had garbled names, and an interface added while the application is open showed no address |
| usb-ecm-link-state | [2393](https://github.com/RenkuOS/Source/pull/2393) | usb_ecm: report the real link state and run at gigabit speed | ten commits in usb_ecm and xhci; rebased on #2006 on 2026-12-30, asked for another look |
| xhci-direct-trb | [2589](https://github.com/RenkuOS/Source/pull/2589) | xhci: put single-TRB transfers directly on the ring | draft, on top of #2393; the speed with the network adapter still has to be measured |
| bfs-journal-ioerror | [1962](https://github.com/RenkuOS/Source/pull/1962) | bfs: fail fsync() and short log writes after a journal failure (follow-up to #1855) | after #1855 a failed journal still returned success from fsync(), a log write that stopped partway counted as written (stale blocks replayed), and "no space in log after sync" still panicked; stacked on #1855 + #1718 |
