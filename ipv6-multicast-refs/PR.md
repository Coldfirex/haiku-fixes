ipv6: release multicast interface references outside the groups lock

Depends on #1285 (this branch is on top of it; the first commit is #1285's).

This ports the IPv4 fix from #802 (c0f6a748ac) to IPv6.

Since baa5890da2 an IPv6 multicast group holds a reference to its interface, and gives it up when the group is deleted. That happens with `sMulticastGroupsLock` held: when a group is left, when its socket is closed, and when `AcquireInterface()` finds the index reused. If the interface was already removed, that is the last reference, and destroying the interface unregisters its device handlers under the device's receive lock. `deliver_multicast()` takes `sMulticastGroupsLock` with that receive lock held, so the two paths take the locks in opposite order.

As in IPv4:

- `MulticastGroupsLocker` is used wherever a group can be deleted: `ipv6_delta_membership()`, `ipv6_leave_group()` (from #1285) and `~ipv6_protocol()`.
- `ReleaseInterface()` queues the reference, and the locker releases the queue after unlocking.
- The queue entry is allocated before the group takes its reference, so giving it up cannot fail.
- `deliver_multicast()` never deletes groups and keeps its plain lock.

Haiku has the same code.

## Known limits

The deadlock itself was not reproduced, neither here nor for IPv4 in #802. Until #1285, it could not be reached with IPv6 at all, because an interface with an IPv6 address was never freed.

## Revert plan

One commit in `src/add-ons/kernel/network/protocols/ipv6/` (3 files): `git revert` it. Nothing depends on it. The lock order inversion is then possible again.

## How this was tested

x86_64 VM, with main's network modules (with #1183, #1285, and with and without this change) loaded over the installed release, inside a snapshot. A 2000 pps IPv6 multicast flood came from another machine while 8 threads joined and left two groups about 30 k times, and the interface was deleted and re-added 3 times:

| | without this change | with it |
|---|---|---|
| rounds | 3/3 clean | 2/2 clean |
| interfaces freed | 3 of 3 each | 3 of 3 each |
| re-add, network after | ok, up | ok, up |
| panics | 0 | 0 |

One more round with this change was lost to a hang while the virtio NIC was reopened after a correct teardown (see #1285). The interface being freed is seen through a test copy of the arp module that logs its uninit.

x86_gcc2: the ipv6 module builds with gcc 2.95.3, no warnings.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

Assisted-by: Claude Opus 5.5
