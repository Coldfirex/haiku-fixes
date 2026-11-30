# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: arp: lift a temporary reject once the address is learned

Target: RenkuOS/Source `main`. One commit, `arp.cpp` only. Independent of
#765 and #766.

When resolving an address fails, its entry is marked ARP_FLAG_REJECT for
ARP_REJECT_TIMEOUT. arp_update_entry() never cleared that flag on an
existing entry, so a reply or request from the host, or "arp -s" for
it, left the reject in place until the entry timed out (#18816).

For an entry that is not permanent, clear the reject when the update
does not ask for one, and take over the update's PUBLISH, PERMANENT and
REJECT flags. When the entry becomes permanent, cancel its timer as is
already done for a local entry, so a pending reject or stale timeout
does not delete it.

This covers the "packet from the host" part of #18816. It probably
also explains the other part, rejects that never expire: a packet from
the host during the 20 second reject replaced the removal timer with the
30 minute stale timer and kept REJECT set.

https://dev.haiku-os.org/ticket/18816

## How this was tested

Proxmox/QEMU VM, virtio_net, x86_64, with a second Haiku machine on the same
LAN as the peer. `arp.cpp` there is identical to main.

| Case | Unpatched | Patched |
|---|---|---|
| Temporary reject, then a packet from the host | stays rejected, ping fails both ways | becomes valid, ping works both ways |
| Permanent reject, then a packet from the host | stays rejected | stays rejected (as intended) |
| Temporary reject, then `arp -s` | ignored, stays rejected | permanent and valid, still there after 25 s |
| Normal ARP resolution | works | works |

The rejects were set up through the ARP syscall, so the part 1 explanation
above comes from reading the code, not from a reproduced failed lookup.
