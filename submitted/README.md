# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| network-prefs-interface | [2486](https://github.com/RenkuOS/Source/pull/2486) | Network preferences: don't lose interface settings and edits | applying an address deleted other saved settings, network events replaced what was being typed, and addresses with a port were saved |
| network-prefs-names | [2479](https://github.com/RenkuOS/Source/pull/2479) | Network preferences: keep copies of names that are freed | the VPN entries had garbled names, and an interface added while the application is open showed no address |
| network-prefs-dns | [2466](https://github.com/RenkuOS/Source/pull/2466) | Network preferences: check, load and save DNS servers correctly | any text was accepted as a DNS server, IPv6 servers became 0.0.0.0, Revert did nothing, and net_server replaced servers entered by hand |
| dhcp-retry-backoff | [2441](https://github.com/RenkuOS/Source/pull/2441) | net_server: don't pause DHCP for a minute without an address | after seven unanswered requests the client waited 60 s even while looking for its first address |
| usb-ecm-link-state | [2393](https://github.com/RenkuOS/Source/pull/2393) | usb_ecm: report the real link state and run at gigabit speed | nine commits in usb_ecm and xhci; approval of 2026-12-29 dismissed by the review fix, asked again |
| bfs-journal-ioerror | [1962](https://github.com/RenkuOS/Source/pull/1962) | bfs: fail fsync() and short log writes after a journal failure (follow-up to #1855) | after #1855 a failed journal still returned success from fsync(), a log write that stopped partway counted as written (stale blocks replayed), and "no space in log after sync" still panicked; stacked on #1855 + #1718 |
