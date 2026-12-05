# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: Upstream Haiku imports: ipv4 multicast (seven commits)

Target: RenkuOS/Source `main`. Seven imported commits and one ledger commit.
Branch: Coldfirex/Source `ipv4-multicast-imports`.

Imports the IPv4 multicast fixes Haiku made in September and October,
original authors kept, plus our `Signed-off-by`. Three of them are ours,
merged upstream first.

- `8d43504781` ipv4: initialize MulticastGroupInterface filter mode to
  include. A new group's filter mode was never initialized.
- `04c75f4b79` ipv4: free IP_MULTICAST_IF address in protocol destructor.
  Every socket that set `IP_MULTICAST_IF` leaked the stored address.
- `533cec96bc` ipv4: Acquire multicast lock in setsockopt. Joining and
  leaving changed the shared multicast state without the receive path's lock.
- `0d904b7833` ipv4: Avoid leaking route references. Every join or leave
  without an explicit interface leaked a route reference.
- `5f092542b6` ipv4: Check that the mutex is locked only in IPv4Multicast.
  Follow-up to `533cec96bc`.
- `be5f346940` ipv4: Clear multicast states with the lock held. Required with
  `5f092542b6`: a closing socket left its groups without the lock (#20386).
- `e6ecc742c1` ipv4: UnblockSource/DropSSM must remove the source address.
  The source was added again instead of removed (IPv4 and IPv6).

All seven applied without conflicts; the IPv4 multicast code and
`ipv6/multicast.cpp` now match Haiku master. The ledger rows are in
`UPSTREAM.md`.

## How this was tested

Proxmox/QEMU VM, x86_64, ipv4 module built from this branch and from main.

- `ipv4_multicast_filter` (a second IP_UNBLOCK_SOURCE or
  IP_DROP_SOURCE_MEMBERSHIP must fail): main fails, this branch passes.
- Joins by interface address and by route work; nothing in the syslog.
