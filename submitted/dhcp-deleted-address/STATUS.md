# net_server: DHCP after the address was deleted

PR: https://github.com/RenkuOS/Source/pull/2591 (opened ready for review 2026-12-31), branch dhcp-deleted-address, head e67b47a4b7, base 6550b3eb7a, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-31)

No RenkuOS PR or issue about it; dupcheck.ps1 lists nothing. #2579 (interface disabled and enabled) and issue #1753 (whole interface deleted) are something else. haiku/haiku, AirOS and R5OS have the same code.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, virtio-net, x86_64 and x86_gcc2h: evidence/, scripts in test/.

- main: no address in 6 of 6 requests after the deletion, on each architecture. With the change: 6 of 6, after 2 seconds.
- The "old address kept" case is only valid on x86_64. On x86_gcc2h, the script had already deleted the address, and starting the old net_server again did not bring it back.
- The entry of family 0 in the evidence that is there all the time is taken to be the empty IPv6 one of net_server's IPv6 clients (by reading, not checked).
- Cause confirmed on stock before the fix: with an empty IPv4 entry added by hand, the address came after 6 s (2 of 2).

Review: merged agent, no blockers. After it: an interface that was removed is not added again (Exists()). Re-reviewed, no blockers.

## Open

- By reading only, not tested: the Exists() check. A removal between the check and the add could still bring the interface back.
- Not tested: a network without a DHCP server, arm64, riscv64.
- Not checked, older than this change: after a NAK while renewing, offers may be dropped for the same reason.
