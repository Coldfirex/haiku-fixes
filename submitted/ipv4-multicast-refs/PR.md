# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: ipv4: release multicast interface references

Target: RenkuOS/Source `main`. One commit on top of the ipv4 multicast
imports PR, which must be merged first.
Branch: Coldfirex/Source `ipv4-multicast-refs`.

get_multicast_interface() returns a referenced interface (since Haiku's
`0d904b7833`), as do get_interface() and get_interface_with_address(), but
the membership helpers never released it. Every join or leave leaked one
reference, so an interface that had been used for multicast was never freed
after it was removed, and could not be added again until reboot.

Those leaked references were also what kept the interface of a multicast
group alive: MulticastGroupInterface stores the interface pointer, uses it
to leave the group, and has no reference of its own.

Each group now takes its own interface reference when it is created and
drops it when it is destroyed, after leaving the group; the helpers release
theirs when they are done.

Groups are created and destroyed with sMulticastGroupsLock held. Releasing
the last reference destroys the interface, which unregisters its device
handlers under the device's receive lock, while the receive path takes
sMulticastGroupsLock with that lock held. So the references are released by
a MulticastGroupsLocker right after it unlocks.

## How this was tested

Proxmox/QEMU VM, x86_64. ipv4 built from main, from the imports branch and
from this branch; the ARP module logged when an interface was destroyed.

Test: a socket joins two groups on the virtio interface (by address and by
route), the interface is removed with `ifconfig --delete`, re-added while
the socket is open, then again after it closed.

| | main | imports only | this PR |
|---|---|---|---|
| Removed interface destroyed | never | never | when the socket closes |
| Re-add after the socket closed | fails (40 s) | fails (40 s) | works at once |

This PR: 16 of 16 runs clean, and 2 of 2 with another host flooding the
group while the socket closed. One earlier run, right after a flood run
while the flooding machine became unreachable, did not free the interface
within 8 s; it did not happen again in the 16 later runs.

While an open socket still holds a group on a removed interface, the
interface cannot be re-added (its handlers are still registered); it can
once the socket is closed.

Join by interface index (MCAST_JOIN_GROUP) could not be tested from
userland: the setsockopt syscall caps option values at 128 bytes and
struct group_req is 136, so every MCAST_* option fails with EINVAL
(separate issue).
