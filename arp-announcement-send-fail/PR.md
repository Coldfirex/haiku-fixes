# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: arp: free the announcement buffer when sending it fails

Target: RenkuOS/Source `main`, after the arp import PR
(6c10ad5bd4, 2cb66f4e2f, af754c7c26) is merged. One commit, `arp.cpp` only.

arp_set_local_entry() sends a gratuitous ARP announcement when an
address is set (imported from Haiku, 2cb66f4e2f). send_data() only
takes ownership of the buffer on success, but the result was ignored,
so the buffer leaked whenever the announcement could not be sent. Free
it on failure, like arp_timer() does for the request buffer.

This fixes imported code, so it is a separate commit rather than an edit
to the import, as UPSTREAM.md asks.

## How this was tested

Proxmox/QEMU VM, virtio_net, x86_64, with a second Haiku machine on the same
LAN capturing with tcpdump.

- Builds with the tree's -Werror flags.
- A debug build forced the announcement's send to fail at boot. Without this
  change the buffer was not freed; with it, it was freed, with no KDL, and
  the VM worked normally.
- Without the debug code: the announcement is still sent at boot, normal ARP
  resolution works in both directions (3 of 3), and failed lookups are
  removed on time.
