ipv6: let a group be left while its interface goes down

`ifconfig --delete` on an interface that has an IPv6 address never frees it. Adding the interface again fails with "General system error", and the network stays down until a reboot. With only IPv4 addresses, the same delete and re-add works at once.

`remove_interface()` calls `Interface::SetDown()`, which marks the interface busy and then takes each datalink down. `ipv6_datagram`'s `ndp_remove_local()` leaves the solicited-node multicast groups of the interface's addresses there, using `IPV6_LEAVE_GROUP` with the interface index. The index is looked up with `get_interface()`, which refuses a busy interface, so the leave fails. The group keeps its reference to the interface, and nothing leaves it later (`RemoveAddresses()` runs after `IFF_UP` is cleared), so the interface can never be freed.

Leaving a group only needs the group, and the group still holds its interface. When the index gives no interface, `IPV6_LEAVE_GROUP` now finds the group by index (new `MulticastFilter::FindState()`) and leaves it through that interface. Joins, and leaves with index 0, are unchanged.

A socket can now also leave a group after its interface was removed. Linux does the same: `ipv6_sock_mc_drop()` finds the membership by interface index without needing the device.

Haiku has the same code.

## Known limits

- `MCAST_LEAVE_GROUP` from #1194 (open) has its own path and would need the same treatment if it can be used on an interface that is going down.
- In one of about 22 delete and re-add cycles on the test VM, the interface was freed correctly, but the re-add then hung while the virtio NIC was reopened (no panic). That is in the virtio driver's close and reopen path, which was never reached with IPv6 before, because such interfaces were never freed.

## Revert plan

One commit in `src/add-ons/kernel/network/protocols/ipv6/` (3 files): `git revert` it. Deleting an interface with an IPv6 address then leaks it again, as before.

## How this was tested

x86_64 VM, with main's network modules (with and without this change) loaded over the installed release, inside a snapshot:

| | before | after |
|---|---|---|
| IPv6 address, `ifconfig --delete`, re-add (no multicast sockets) | never freed, re-add fails (also on the stock release's modules) | 5/5 freed and re-added at once |
| 2000 pps IPv6 multicast flood, 8 threads joining and leaving ~30 k times, 3 deletes | 0 of 3 freed, network lost | 5/5 rounds: 3 of 3 freed, every re-add ok, network up, no panic |

The interface being freed is seen through a test copy of the arp module that logs its uninit. The flood rounds ran with #1183 also applied, and two of them with the IPv6 multicast lock-order change that will be proposed on top of this one.

x86_gcc2: the ipv6 module builds with gcc 2.95.3, no warnings.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

Assisted-by: Claude Opus 5.5
