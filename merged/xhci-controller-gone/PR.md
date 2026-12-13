# xhci: handle a controller that has left the bus

On a Dell XPS 15 9560 the USB-C port is an Intel Alpine Ridge Thunderbolt 3 controller (8086:15b5 xHCI behind 8086:1576 bridges). The firmware powers the whole chip off when the last device is unplugged, so pulling a USB drive out of that port makes the xHCI controller vanish from the bus: all its registers read `0xffffffff`.

## Before

- The root hub read every `PORTSC` as all ones, meaning connected, enabled and over current, with every change bit set. The hub explore thread reset ports and enumerated phantom devices forever, logging about four lines a second (`port N is in an over current state`, `debouncing port N failed`, `could not stop endpoint: Operation timed out`).
- Every xHCI command waited out its 800 ms timeout.
- The real device was never reported removed. A mounted volume stayed mounted on a disk that no longer existed, and anything that touched it stalled, for example Tracker's Mount menu.

## Change

The driver now detects a vanished controller the way Linux does (`xhci_hc_died`): `USBSTS` reads all ones, which no real status register can hold. Once detected:

- the root hub reports each port as disconnected, once, so the hub removes the devices behind it and usb_disk drops the disk;
- commands, transfers, doorbells and port feature requests fail at once with `B_DEV_NOT_READY`;
- the interrupt handler stops claiming interrupts;
- cancelling transfers frees the TDs directly, instead of keeping them for hardware that will not return.

Bringing the port back when a device is plugged in again would need PCI hotplug. This PR doesn't add that: the port stays dead until a reboot. Replugging is harmless.

## Testing

Tested on the XPS 15 9560 with a Seagate USB 3 drive on a USB-A-to-C adapter in the Thunderbolt port. The driver was built at the installed system's revision; the patch applies unchanged to main and to that revision. The machine also carries #992, #1013 and #1021, which are needed for that port to work at all.

| Case | Before | After |
|---|---|---|
| Mounted, idle, unplug | endless phantom-port loop; volume stays mounted; Mount menu stalls | `controller is gone`, `device removed` on all 4 ports, log quiet (0 lines in 15 s), volume unmounted |
| Plug back in after that | — | nothing happens, no errors (needs hotplug) |
| Not mounted, unplug | same loop | same clean removal, no errors |
| Mounted, unplug during writes | — | USB side removed cleanly (see note) |

**Note on unplugging during writes.** The USB layer behaves correctly: the disk is removed. Above it, BFS keeps a transaction open when it can't write its journal to a disk that is gone. The page writer then retries the file's dirty pages forever, and the next transaction panics with `last transaction (3) still open!` (here when the stuck `dd` was killed). That is an existing BFS journal error-handling bug, not something this PR touches. Before this PR the same state was reached as a stall instead.

QEMU can't reproduce this: it returns 0, not all ones, for reads from a device that has gone, so there is no VM test.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
