# Pull request description (v2, after review)

Title: ipv4: release multicast interface references outside the groups lock

Target: RenkuOS/Source `main`. One commit on main 361919cc.
Branch: Coldfirex/Source `ipv4-multicast-refs` (force-push replaces v1).

Multicast groups hold a reference to their interface (#971), and the membership helpers hold one while they work. Several of these were released with sMulticastGroupsLock held: when a group was deleted, when AcquireInterface() found the index reused, in the helpers (whose callers took the lock), and in IP_MULTICAST_IF. Releasing the last reference destroys the interface, which unregisters its device handlers under the device's receive lock, while deliver_multicast() takes sMulticastGroupsLock with that receive lock held: a lock order inversion whenever the interface had already been removed.

This adds MulticastGroupsLocker, used wherever a group can be deleted. Groups no longer release their reference directly; ReleaseInterface() queues it, and the locker releases the queue after unlocking. The queue entry is allocated before the group takes its reference (in GetState(), when the group is created), so giving it up cannot fail and there is no fallback that releases under the lock. The helpers take the locker themselves and release their own reference after it unlocks, and IP_MULTICAST_IF checks the address before taking the lock. Main's AcquireInterface(), with its index-reuse check, is kept.

## How this was tested

Proxmox/QEMU VM (VM 108), x86_64, virtio-net. ipv4 built from main 361919cc and from this branch, installed in turn in non-packaged; the ARP module logged each time an interface was destroyed (its uninit_protocol), so a removed interface could be seen to be freed. Every run starts from a fresh boot. Builds also checked on x86_gcc2.

The test: 8 threads join two groups in a loop (239.1.2.3 by interface address, 239.1.2.4 by route), receive for up to 250 ms, then leave and close. While it runs, the interface is removed with `ifconfig --delete /dev/net/virtio/0` and re-added 4 s later, 3 times. At the end the network is checked (re-add, route, ping).

With another host sending 2000 datagrams/s to 239.1.2.3 (about 90,000 delivered per run):

| | runs | removed interfaces freed | re-add / network | KDL |
|---|---|---|---|---|
| main | 3 | 6 of 9 | failed in 1 run | 0 |
| this PR | 3 | 9 of 9 | ok | 0 |

Without traffic, closing half of the sockets while still joined (about 730 per run):

| | runs | removed interfaces freed | re-add / network | KDL |
|---|---|---|---|---|
| main | 3 | 9 of 9 | ok | 0 |
| this PR | 3 | 9 of 9 | ok | 0 |

The deadlock itself did not reproduce on main in these runs; the window is between the last release and a delivery on the same device.

Two problems found while testing exist on main as well, and are not changed here:

- Closing a socket that is still joined while datagrams for the group arrive panics in deliver_multicast() (General Protection Exception, the walk of `socket->first_protocol` reads 0xdeadbeefdeadbeef). On close the stack uninits the protocols top-down, so the UDP endpoint is freed before ~ipv4_protocol removes the socket's groups, and a delivery in between follows the freed protocol. Reproduced with one thread on main. The flood test above therefore always leaves before closing. Separate PR to follow.
- Under a flood, a removed interface is now and then not freed even with no multicast socket open (1 of 4 such runs on main; once on this branch, in a run started without a reboot right after another test, and 0 of 3 from fresh boots); the failing main run in the first table may be the same thing.

Join by interface index (MCAST_JOIN_GROUP) cannot be tested from userland: the setsockopt syscall caps option values at 128 bytes and struct group_req is 136, so every MCAST_* option fails with EINVAL (separate issue).

Assisted-by: Claude Opus 5.5
