## Summary

After the IPv4 address of an interface is deleted with `ifconfig --delete <interface> inet <address>`, DHCP gets no address for that interface any more until a restart, not even with `ifconfig <interface> auto-config`.

- **Cause:** a DHCP server usually sends its replies to the address it offers (RFC 2131, section 4.1). The stack accepts such a packet only while the interface has an IPv4 address entry that is not configured yet. The entry is there after an interface was added, but deleting the address removes it, too, so the offers are dropped.
- **Change:** the DHCP client adds an empty IPv4 entry before it asks, if the interface has none. It doesn't do this if the interface itself is gone, as adding an address would bring the interface back.

DHCP clients on Linux and the BSDs usually receive the replies through a raw or packet socket, and don't depend on the address entries.

## Revert plan

Revert commit e67b47a4b7. Nothing else depends on it, and no settings are changed.

## How this was tested

`net_server` built from `main` without and with this change, on hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, with a virtio network card and a real DHCP server. Except where noted, the table shows what `ifconfig <interface> auto-config` did, with the same result on both architectures. The first case was not tested without the change on x86_gcc2h.

| | Before | With this change |
|---|---|---|
| Address still there | address after 2 seconds (x86_64) | address after 2 seconds |
| `net_server` started again after the address was deleted (x86_gcc2h) | none within 70 seconds | address after 2 seconds |
| Address deleted, 3 times | none within 70 seconds, each time | address after 2 seconds, each time |
| Again, without deleting, 3 times | none within 70 seconds, each time | address after 2 seconds, each time |

- **No leftover entries:** the interface had the same number of address entries after each of the 7 requests on each architecture.
- **Static address** in the settings file: set as before, no extra entry.

## Known limits

- Deleting the address doesn't start DHCP by itself, as before. It takes `ifconfig <interface> auto-config`, or a link change.
- Not tested: an interface that is removed while DHCP runs, a network without a DHCP server, arm64, and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
