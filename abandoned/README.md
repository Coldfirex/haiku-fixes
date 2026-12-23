# Abandoned

Dropped changes. Keep the folder as a record.
Do not re-push. Do not `git apply` these on current master.

| Folder | Gerrit | Why |
|---|---|---|
| bmessage-reply-slot-leak | [RenkuOS 1345](https://github.com/RenkuOS/Source/pull/1345) | Superseded by #962 (wainohito), merged 2026-12-13 with the same fix. |
| virtio-block-blksize-zero | [11833](https://review.haiku-os.org/c/haiku/+/11833) | Spec does not define a fallback for blk_size == 0; no known host sends it. |
| udp-receiveerror | never submitted | ReceiveError early return is not a leak. Consumer frees on error. |
| ipv4-error-received | never submitted | Only freed on error returns. Consumer already frees. |
| ipv6-error-received | never submitted | Same as ipv4-error-received. |
| mediaplayer-stop-uninit | never submitted | #18714 fixed by [11966](https://review.haiku-os.org/c/haiku/+/11966) (nipos). Their version is different. |
| mouse-usb-device-not-ready | never submitted | B_DEV_NOT_READY means the device was removed; retrying leaks the watcher, fd and HIDDevice and cannot revive it. |
| wifi-ssid-group | never submitted | Superseded: RenkuOS merges same-name networks (WirelessNetworkMenuItem::MergeSameName). |
| wireless-autojoin-retry | never submitted | Superseded: RenkuOS retries auto-join after kAutoJoinTimeout. |
| usb-disk-optical-transfer-cap | never submitted | Superseded: the DVD Babble is an xhci bug, fixed in xhci-physical-fragment (RenkuOS PR 995); no usb_disk transfer cap needed. |
| touchpad-multifinger-liftoff | never submitted | Superseded: RenkuOS main has the Haiku fix 188da55f7 (restart movement after 2-finger scroll); no jump seen on the XPS 15 9560 with PR 1019. The remaining extras were a behavior choice Haiku did not make. |
| power-daemon-brightness-keys | never submitted | Superseded: acpi-video-brightness reworked to send Brightness Up/Down keys handled by Shortcuts, as thinkpad_hkey/sony_snc do in main. |
| udp-loopback-checksum | never submitted | Makes loopback UDP worse: the cheaper sender floods the receiver (60 KB datagrams 10.0 -> 6.3 Gbit/s, -w 1M 18 -> 11, 8 Gbit/s rate 6.7 -> 3.4). #18730 is covered by tcp-local-throughput + udp-receive-buffer + udp-bind-connected. |
| kernel-vm-reserve-pages-wakeup | RenkuOS [1092](https://github.com/RenkuOS/Source/pull/1092) (closed) | Same change as RenkuOS #902 (idumych), which has the review history; closed in favour of it. |
| page-writer-truncated-transfer | [RenkuOS 1757](https://github.com/RenkuOS/Source/pull/1757) | Closed 2026-12-23 (user decision) on the advice of 12akakor and KevinAdams05: no effect after #1774 (2.62 vs 2.63x data written; 17,804 vs 17,422 writes), and the unlocked virtual_end read can tear on 32-bit; an extra write is safer. Conflicted with #1779. |
