# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: Upstream Haiku imports: arp (6c10ad5bd4, 2cb66f4e2f, af754c7c26)

Target: RenkuOS/Source `main`. Three imported commits and one ledger commit.

Imports three ARP commits from Haiku with `git cherry-pick -x`, original
authors kept, plus our `Signed-off-by`:

- `6c10ad5bd4` arp: free request_buffer when the cache entry is destroyed.
  An entry destroyed while it was still resolving leaked the request buffer
  it kept for retries.
- `2cb66f4e2f` arp: send ARP gratuitious announcement on interface
  address(es) change. Fixes upstream #20358: other hosts and the router did
  not learn a newly configured address until we sent them traffic.
- `af754c7c26` arp: Unify request buffer preparation. Follow-up to the
  previous commit; removes the code it duplicated.

All three applied without conflicts. After the import, `arp.cpp` matches
Haiku master except for our own changes (the local-address override and the
ioctl checks). The ledger rows are in `UPSTREAM.md`.

## How this was tested

Proxmox/QEMU VM, virtio_net, x86_64, with a second Haiku machine on the same
LAN capturing with tcpdump.

- Builds with the tree's -Werror flags.
- VM reboot captured from the other machine: without the import, the VM
  announces nothing at boot; with it, it sends one gratuitous ARP
  ("who-has 192.168.250.133 tell 192.168.250.133").
- Five failed lookups: the reject entries were removed on time. Thirty rounds
  of deleting an entry while it was still resolving: no crash, nothing
  logged.
- Normal ARP resolution in both directions, 3 of 3.

Note for a follow-up: the imported announcement code ignores `send_data()`'s
result, so a failed send leaks the buffer. Not fixed here, since imports go
in verbatim.
