# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: arp: write the reply header back into the buffer

Target: RenkuOS/Source `main`. One commit, `arp.cpp` only. Independent of
`arp: free queued packets the device did not take`; either can go first.

handle_arp_request() turns the received request into the reply by changing
the ARP header in place and sending the same buffer back. The header comes
from a NetBufferHeaderReader, which works on a copy when the header is not
contiguous in the buffer. In that case the changes were lost and the request
went out again unchanged instead of a reply.

Pass the reader to handle_arp_request() and Sync() it before sending. Sync()
writes only when the reader holds a copy.

## How this was tested

Proxmox/QEMU VM, virtio_net, x86_64, with a second Haiku machine on the same
LAN as the peer. `arp.cpp` there is identical to main.

With the drivers I have, ARP headers arrive contiguous, so this does not show
in normal use. A debug build split requests from the peer after 14 bytes, so
direct_access() failed and the reader had to use its copy:

- Unpatched: the request was sent back unchanged. The peer never got a reply,
  marked the entry `reject`, and ping failed 0 of 3.
- Patched: a proper reply went out. The peer resolved the VM and ping worked,
  3 of 3.

Without the debug code: the peer deletes its ARP entry for the VM and pings
it, 3 of 3 replies.
