# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| pch-i2c-bus-recovery | [779](https://github.com/RenkuOS/Source/pull/779) | pch_i2c: recover the bus after a timed-out transfer | |
| arp-protocol-teardown | [793](https://github.com/RenkuOS/Source/pull/793) | arp: unregister handlers if init fails; drop entries on uninit | |
| network-prefs-gateway-fallback | [794](https://github.com/RenkuOS/Source/pull/794) | network: keep the static gateway across interface down/up | one PR with net-server-reapply-gateway |
| net-server-reapply-gateway | [794](https://github.com/RenkuOS/Source/pull/794) | network: keep the static gateway across interface down/up | one PR with network-prefs-gateway-fallback |
| import-haiku-ipv4-multicast | [801](https://github.com/RenkuOS/Source/pull/801) | Upstream Haiku imports: ipv4 multicast (seven commits) | |
| ipv4-multicast-refs | [802](https://github.com/RenkuOS/Source/pull/802) | ipv4: release multicast interface references | needs 801 merged first |
| nvme-no-apst-quirk | [956](https://github.com/RenkuOS/Source/pull/956) | nvme_disk: add a quirk to keep APST off on the SK hynix PC300 | approved |
| page-writer-fair-quota | [960](https://github.com/RenkuOS/Source/pull/960) | kernel/vm: modified-page quota: wait only for a fair share of the global quota | |
| bfs-log-wrap | [981](https://github.com/RenkuOS/Source/pull/981) | bfs: fix log entries that fill the log or end at its end | |
| nvme-firmware-revision | [982](https://github.com/RenkuOS/Source/pull/982) | nvme_disk: report the firmware revision | |
| bfs-index-enospc | [994](https://github.com/RenkuOS/Source/pull/994) | bfs: don't commit half updated indices when the disk is full | |
| xhci-physical-fragment | [995](https://github.com/RenkuOS/Source/pull/995) | xhci: keep physical bulk TDs within the current fragment | |
| i2c-hid-extended-irq | [1010](https://github.com/RenkuOS/Source/pull/1010) | i2c_hid: use a plain interrupt as input-ready line | issue 702 |
| hid-precision-touchpad | [1019](https://github.com/RenkuOS/Source/pull/1019) | hid_shared: add a protocol handler for Precision Touchpads | depends on #1010 |
| nvme-ctrlr-reset-unused-qpairs | [1020](https://github.com/RenkuOS/Source/pull/1020) | libnvme: only disable and fail the I/O queue pairs that are in use | commit 1 of 1020 |
| nvme-timeout-reset | [1020](https://github.com/RenkuOS/Source/pull/1020) | nvme_disk: reset the controller when a command times out | depends on #956 |
| udp-bind-connected | [1039](https://github.com/RenkuOS/Source/pull/1039) | udp: allow a connected endpoint beside another on the same address |  |
| udp-receive-buffer | [1040](https://github.com/RenkuOS/Source/pull/1040) | udp: default to a 128 KB receive buffer |  |
| tcp-local-throughput | [1041](https://github.com/RenkuOS/Source/pull/1041) | tcp: fix window update handling, short delayed ACK on local routes | 4 commits |
| xhci-controller-gone | [1043](https://github.com/RenkuOS/Source/pull/1043) | xhci: handle a controller that has left the bus |  |
