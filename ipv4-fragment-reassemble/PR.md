# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: ipv4: check fragment ranges in 32 bits; keep buffers on merge failure

Target: RenkuOS/Source `main`. One commit, `ipv4.cpp` only.

reassemble_fragments() computed the end of a fragment in 16 bits:

	end = start + TotalLength() - HeaderLength()

With an offset near 65528, or a total length shorter than the header,
that wraps, so a bogus fragment either fails the start >= end check or
corrupts fBytesLeft and IsComplete(). Compute start and end in 32 bits and
reject a fragment that ends past IP_MAXPACKET, or whose total length is
shorter than its header. Do that before the packet is looked up: a new
packet only gets its timeout with its first fragment, and returning
between the two would leave it in the hash forever.

ipv4_receive_data() does not check that the total length covers the
header, but it trims the buffer to that length first, so such a packet is
dropped further on anyway. The check keeps the reassembly state consistent
and rejects the fragment up front.

FragmentPacket::Reassemble() takes each buffer off the list before merging
it. merge() frees neither buffer on failure, but the error was returned
with those buffers off the list, so deleting the packet did not free them.
And if the caller's buffer had not been taken off the list yet, deleting
the packet freed it while the caller freed it again. Put every taken buffer
except the caller's back on the list, and take the caller's off it, before
returning the error.

## How this was tested

Proxmox/QEMU VM, x86_64, with a second Haiku machine on the same LAN.

- Fragmented pings of 3000, 20000, 60000 and 65507 bytes (the largest
  legal packet, ending exactly at IP_MAXPACKET) both ways, unpatched and
  patched.
- Fragments arriving in reverse order are reassembled correctly.
- Crafted fragments with a total length shorter than the header, sent over
  loopback with IP_HDRINCL: nothing delivered and no crash, unpatched or
  patched (see above).
- A debug build that kept one host's fragments apart until Reassemble() and
  made its first three merges fail: the packets were dropped with no crash,
  both when the failing merge was into the caller's buffer and when the
  caller's buffer had not been reached yet; everything after that worked.
  The third case (failing after the caller's buffer) was not reached.
