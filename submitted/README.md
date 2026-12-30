# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| network-prefs-ifrevert | [2538](https://github.com/RenkuOS/Source/pull/2538) | Network preferences: fix Revert for IPv4 and IPv6 | Revert did nothing without saved settings, could keep the changed address of the other panel, and removed settings like the MTU that were changed meanwhile |
| net-server-disabled | [2562](https://github.com/RenkuOS/Source/pull/2562) | net_server: leave disabled interfaces down | a disabled interface came up again at every boot, and a plugged-in network adapter ignored its saved settings |
| network-prefs-hostname | [2561](https://github.com/RenkuOS/Source/pull/2561) | Network preferences: check the hostname, and support Revert | any text was saved as the hostname, errors were not reported, and Revert did nothing |
| network-prefs-revert | [2529](https://github.com/RenkuOS/Source/pull/2529) | Network preferences: keep the settings of services that are turned off | turning a service off and on, or Revert, replaced its port and arguments by the defaults |
| network-prefs-names | [2479](https://github.com/RenkuOS/Source/pull/2479) | Network preferences: keep copies of names that are freed | the VPN entries had garbled names, and an interface added while the application is open showed no address |
| usb-ecm-link-state | [2393](https://github.com/RenkuOS/Source/pull/2393) | usb_ecm: report the real link state and run at gigabit speed | nine commits in usb_ecm and xhci; approval of 2026-12-29 dismissed by the review fix, asked again |
| bfs-journal-ioerror | [1962](https://github.com/RenkuOS/Source/pull/1962) | bfs: fail fsync() and short log writes after a journal failure (follow-up to #1855) | after #1855 a failed journal still returned success from fsync(), a log write that stopped partway counted as written (stale blocks replayed), and "no space in log after sync" still panicked; stacked on #1855 + #1718 |
