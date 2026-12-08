# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: arp: unregister handlers if init fails; drop entries on uninit

Target: RenkuOS/Source `main`. One commit, `arp.cpp` only.
Branch: Coldfirex/Source `arp-protocol-teardown`.

arp_init_protocol() registers the ARP handler, then the IPv4 handler,
then allocates the protocol. If a later step failed, the handlers that
were already registered stayed registered. register_device_handler()
refuses a type that is already registered, so every later attempt to
set up IPv4 on that device failed as well.

arp_uninit_protocol() deleted the protocol while cache entries created
through it still pointed at it. A later timer or reply then used the
freed protocol.

Unregister the handlers again when init fails. On uninit, unregister
the handlers first, then remove and delete every cache entry that
belongs to this protocol, the same way arp_remove_local_entry() does.

## How this was tested

Proxmox/QEMU VM, x86_64, main's arp.cpp with and without this commit.
Both test builds had the same two test-only additions: a log line
counting the cache entries that point at the protocol being freed, and
a forced allocation failure on the second arp_init_protocol() call.

Test: start resolving an address that does not answer (ping), remove
the interface with `ifconfig --delete`, then add it again.

| | Unpatched | Patched |
|---|---|---|
| Entries still pointing at the freed protocol | 2 | 0 (removed first) |
| Result | VM locked up within a second (twice) | interface removed normally |
| Re-add after the forced init failure | not reached | next attempt succeeds, network back |

The unpatched lock-up happened before the re-add, so the init-failure
leak was not observed on its own; the refusal of a second registration
is in register_device_handler().
