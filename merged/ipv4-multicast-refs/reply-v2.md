Thanks, reworked as you suggested and force-pushed:

- Rebased on main (one commit on 361919cc).
- Main's `AcquireInterface()` is kept, including the index-reuse check.
- `MulticastGroupsLocker` is kept and used wherever a group can be deleted (both membership helpers, `~ipv4_protocol`). `ReleaseInterface()` now only queues the reference, and the locker releases the queue after unlocking. The helpers' own `put_interface()` happens after the locker unlocks too. While going through every release I found one more under the lock, in `IP_MULTICAST_IF`; it now checks the address before locking.
- The list node is allocated in `GetState()` before the group takes its reference and is owned by the group, so releasing can't fail and the nothrow fallback is gone. `AcquireInterface()` takes the node as well, for its "index reused" path.

Testing (VM, x86_64, virtio-net, fresh boot per run). The ARP module logs each interface teardown, so you can see whether a removed interface was freed. 8 threads join/receive/leave in a loop (one group by address, one by route), while the interface is removed with `ifconfig --delete` and re-added, 3 times per run:

- With 2000 datagrams/s arriving for the group: this PR 3/3 runs clean (9 of 9 removed interfaces freed, re-add and network OK, no KDL). Main: 2/3 clean; in one run no removed interface was freed and the re-add failed.
- Without traffic, half the sockets closed while still joined: main and this PR both 3/3 clean.
- The deadlock itself didn't reproduce on main in these runs.

Two things I found that exist on main as well and that this PR doesn't change:

1. Closing a socket that is still joined while datagrams for its group arrive panics in `deliver_multicast()`. The stack uninits the protocols top-down, so the UDP endpoint is freed before `~ipv4_protocol` removes the groups, and a delivery in that window walks the freed `socket->first_protocol` (GPF, register holds 0xdeadbeef…). Reproduced with a single thread on main. That's why the flood test leaves before it closes. I'll send a separate PR.
2. Under a flood, a removed interface is occasionally not freed even with no multicast socket open, so it isn't caused by the group references. The failing main run above may be this.

Details and tables are in the updated description.
