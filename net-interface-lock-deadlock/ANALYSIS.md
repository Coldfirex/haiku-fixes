# Network deadlock at boot: lock order and fix idea (2026-12-15)

- device_consumer_thread(): holds receive_lock while it calls the handler;
  IPv4 then takes sLock ("net interfaces") and the Interface's fLock.
- CreateDomainDatalinkIfNeeded(): holds fLock and calls the protocols' init,
  which calls register_device_handler() and so takes receive_lock.

Opposite orders. get_interface() already releases sLock before this call, for
the same reason, but fLock is still held.

Also in Haiku master (same code there) and air/OS master (receive_lock there is
taken once per batch, same order) and R5OS main (under haiku/src/..., same
locking). So nobody has fixed it, as of 2026-12-15.

Idea, not written or tested: the consumer takes a reference to the handler
under a short list lock and calls it without receive_lock; registering then
only needs the list lock. unregister_device_handler() must wait until no call
is running, and must not do so with fLock held, or the deadlock moves there.
To check: the callers of unregister_device_handler() and down_device_interface().
Test: a program that asks for the IPv6 address of a fresh interface in a loop
while IPv4 packets arrive; plus 30 or more reboots with and without the fix.

## Fix written 2026-12-15, NOT compiled or tested yet
Branch net-receive-lock-order (local), net-receive-lock-order.patch. As in the
idea above, with receive_lock kept for the list. Open PRs on the same files:
#946, #1112, #1268, #1287, #1353; none changes this locking. Left as before:
unregistering with the interface lock held (only when creating a datalink
fails) can still wait for a handler that needs that lock.

## Tests 2026-12-15/16, VM 109 (x86 gcc2 hybrid, kernel and stack from c95e3026c6)
- Both builds clean (also x86_64 on the laptop, where it booted with network).
- 30 hard resets each: 30 of 30 with network, with and without the fix. Says
  nothing about the deadlock, it did not happen without the fix either.
- One unfixed boot stayed offline for about 13 minutes until the next reset;
  nobody looked at the screen, so only a suspicion.
- Deleting and re-adding the interface is no trigger here, see TODO.md
  (readd.sh, readdrun.txt).
- Next: test-only stacks that sleep 2 s with the interface lock held.
