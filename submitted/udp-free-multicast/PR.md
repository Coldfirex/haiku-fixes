# Pull request description

Title: udp: let ipv4 leave a socket's multicast groups when it is freed

Target: RenkuOS/Source `main`. Stacked on #802 (uses its MulticastGroupsLocker); only the last commit is new.
Branch: Coldfirex/Source `udp-free-multicast`.

Stacked on #802 (it uses MulticastGroupsLocker from there); only the last commit, "udp: let ipv4 leave a socket's multicast groups when it is freed", is new here.

Closing a UDP socket that is still a member of a multicast group can panic in deliver_multicast() if a datagram for the group arrives at the same time:

```
PANIC: Unexpected exception "General Protection Exception" occurred in kernel mode! Error code: 0x0
Thread 154 "/dev/net/virtio/0 consumer" running on CPU 1
 7 deliver_multicast[clone .part.0] (net_protocol_module_info*, net_buffer*, bool) + 0x23c
 8 ipv4_receive_data[clone .localalias] (net_buffer*) + 0xb35
 9 device_consumer_thread(void*) + 0x154
r10 0xdeadbeefdeadbeef
```

The faulting instruction is the `protocol->module != module` test in the loop that walks `ipProtocol->socket->first_protocol`; r10 is the `next` pointer of the freed UDP endpoint.

The protocols of a socket are uninitialized from the top of the chain (uninit_domain_protocols()), so the UDP endpoint is deleted before ipv4_protocol, whose destructor is what removes the socket's groups. A delivery in between finds a group that is still registered and follows the freed endpoint. Haiku has the same code.

Nothing told the ipv4 protocol earlier that the socket was going away, because udp_free() did not pass the call on. Now it does, and ipv4_free() leaves the socket's groups before any protocol of the socket is uninitialized; deliver_multicast() holds the same lock, so no delivery can reach the endpoint afterwards. The destructor still clears them for sockets that are never freed. This is where BSD drops the memberships too: udp_detach() -> in_pcbfree() -> inp_freemoptions(); Linux drops them in inet_release() (ip_mc_drop_socket()) before the protocol's close.

UDP is the only protocol above ipv4 with a deliver_data hook, so the only one deliver_multicast() can reach this way. IPv6 has the same walk, but never clears a socket's groups at all; that needs its own change.

## How this was tested

Proxmox/QEMU VM, x86_64, virtio-net, fresh boot per run. ipv4 (and udp) from main, from #802 alone, and from this branch, installed in non-packaged. Another host sends 2000 datagrams/s to 239.1.2.3. 8 threads join two groups in a loop, receive, then either leave and close or close while still joined (alternating); meanwhile the interface is removed with `ifconfig --delete` and re-added, 3 times.

| | runs | KDL | clean |
|---|---|---|---|
| main | 1 | 1 (within seconds) | 0 |
| #802 alone | 1 | 1 (within seconds) | 0 |
| this PR | 4 | 0 | 3 |

With this PR each run closed about 18,000 sockets while joined and delivered about 90,000 datagrams. The fourth run had no KDL but hit an unrelated, pre-existing problem also seen on main: removing the interface under traffic sometimes gets stuck after the device is closed, so the interface is not freed and cannot be re-added. The panic also reproduces on main with a single thread.

Built on x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
