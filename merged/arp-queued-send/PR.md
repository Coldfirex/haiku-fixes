# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: arp: free queued packets the device did not take

Target: RenkuOS/Source `main`. One commit, `arp.cpp` only. Independent of
`arp: write the reply header back into the buffer`; either can go first.

When an entry is resolved, MarkValid() sends the packets that were queued
while waiting for the reply. send_data() only takes ownership of the buffer
on success, but the result was ignored, so every packet that failed to go
out at that point leaked. Free it on failure, like arp_timer() does for the
request buffer.

## How this was tested

Proxmox/QEMU VM, virtio_net, x86_64. `arp.cpp` there is identical to main.

- Every send path below ARP (ethernet_frame, the ethernet device's write and
  ETHER_SEND_NET_BUFFER paths, virtio_net) frees the buffer only on success,
  so this cannot free it twice.
- A debug build forced send_data() to fail for packets queued to one test
  host. Unpatched, the buffer was dropped without being freed. Patched, it
  was freed, with no KDL, and later traffic to that host worked.
- Without the debug code: deleting the ARP entry for a host and pinging it
  still delivers the queued first packet (icmp_seq=0), 3 of 3 replies.
