## Summary

This speeds up receiving with USB network adapters on controllers that are slow to fetch from memory. On the USB-C port of my laptop, which has a USB controller behind a Thunderbolt chip, a Realtek RTL8156B adapter received only a third of what it could.

This is a draft: the speed of this exact version on the network adapter still has to be measured. The numbers below come from an earlier test build.

It builds on #2393 and has to go in after it. Until then, the commits of that PR show up here as well, and together they are over the 1000 line limit of the policy check. This change alone is about 200 lines. Only the last two belong to this one:

- **xhci: keep the ring empty until its dequeue pointer is set.** When transfers are cancelled, the driver empties the ring and then moves the controller's dequeue pointer to its start, without holding the endpoint's lock. An endpoint that was still starting may only really stop during that command. Until then it could report an event for an old transfer, which then ended a new one that had not run, or it could run a new transfer that was about to be cancelled. New transfers now stay off the ring until the pointer is set, and events are ignored. They are cancelled with the others, as was already the case for those queued while the endpoint is being stopped.
- **xhci: put transfers of a single TRB directly on the ring.** Each transfer was a Link TRB on the ring to a separate piece of memory, and a Link TRB back. The controller has to fetch both for every transfer. A bulk or interrupt transfer with only one TRB now takes the place of the Link TRB on the ring. The Event Data TRB after it stays the same.

The first is needed for the second: with the transfers on the ring itself, the controller must not find an old one there.

Linux also puts the TRBs of bulk transfers directly on the ring (`xhci_queue_bulk_tx()` in `drivers/usb/host/xhci-ring.c`). Haiku has the same Link TRBs for each transfer as we do.

## Things to know

- Bay Trail controllers, the VL805 and the controllers with the prefetch quirk keep the Link TRBs. They are known to use or report TRBs that are out of date, and here the same ones are written again for each transfer.
- Control and isochronous transfers, and those with more than one TRB, still use Link TRBs. So does a transfer whose Event Data TRB is at the start of the ring.
- The TRBs of a finished bulk or interrupt transfer are now cleared, so that the controller can't find an old one next to a new transfer.
- #548 changes `CancelQueuedTransfers()` and `_LinkDescriptorForPipe()` as well, and conflicts with this and with #2393. #1521, #2420 and #2525 change other parts of xhci.

## Revert plan

"xhci: put transfers of a single TRB directly on the ring" can be reverted alone, which brings back the Link TRBs. "xhci: keep the ring empty until its dequeue pointer is set" can only be reverted after it. Nothing is stored on disk.

## How this was tested

**Speed, earlier test build:** Dell XPS 15 9560, x86_64, RTL8156B (0bda:8156), 1 Gbit/s, receiving over TCP. Only incoming transfers were put on the ring directly, and it was switched on and off while running, within one boot.

| Port | Link TRBs | Directly on the ring |
|---|---|---|
| USB-C (controller 8086:15b5, behind Thunderbolt) | 233 to 329 Mbit/s | 730 to 862 Mbit/s |
| USB-A (controller 8086:a12f, chipset) | 791 to 874 Mbit/s | 765 to 899 Mbit/s |

**This version in QEMU (qemu-xhci), x86_64 and x86_gcc2h, on hrev60072+4859 (built 2026-12-29):** the USB bus manager, the host controller drivers and usb_ecm were replaced with those of this branch.

- Normal use, with usb-net, a USB disk and a USB keyboard: downloads and uploads with the right checksums, the network interface taken down and up while receiving, the adapter unplugged three times and the disk twice under load. Everything worked again after being plugged in, and the files on the disk were the same. No crash.
- A test-only change that forces recoveries during network traffic, makes some of them fail, skips some of the stops, and adds events for old transfers:

| | x86_64 | x86_gcc2h |
|---|---|---|
| Recoveries | 231 | 121 |
| of those, made to fail | 34 | 12 |
| Endpoints still running after the dequeue command | 11 | 28 |
| Transfers kept off the ring meanwhile | 182 | 46 |
| Events ignored meanwhile | 119 | 63 |
| Added events that ended a wrong transfer | 0 of 10 | 0 of 5 |

After each recovery made to fail, the network worked again when the adapter was plugged in again, at the first try. No transfer ended twice, and there was no crash. Without the first commit, added events did end transfers that had not run, on both architectures.

**This version with a USB-C stick on the Dell laptop, x86_64, hrev60072+4281 (built 2026-12-25):** a Lexar stick (21c4:0809) on the USB-C port. Writing 512 MB, reads of mixed lengths and four readers at once: all data was right, and there were no new errors in the log. On the same data, the stick reads equally fast with and without this change, for example 63 to 73 against 62 to 73 MB/s in 64 KiB blocks. So this shows that nothing broke, not a gain.

## Known limits

- Not done yet: this version with the network adapter, on the USB-A and on the USB-C port. I'll add the numbers before this is ready for review.
- The gain was only seen on one controller and with one network adapter.
- After a transfer that ends with a data buffer error, its TRBs stay on the ring until they are used again. I haven't checked with the specification whether the endpoint halts there.
- If a stopped endpoint can't be reset because the command fails, later transfers on it wait until the next cancel.
- `RecoverEndpoint()` only runs on Bay Trail controllers in normal use, and I have none. Only the forced test in QEMU covers it.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
