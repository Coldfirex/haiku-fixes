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

## Third sighting, with lock holders (headless-boot, VM 108, 2026-12-16 00:11)
x86_64, nightly 2732 with a #1448 test kernel, network files unchanged.
108-2026-12-16-0011-*.png. "/dev/net/virtio/0 consumer" holds "device
interface receive" and "net interfaces" and waits for the interface lock;
SLAAC (net_server) holds that one and waits for "device interface receive"
in register_device_handler(). Not recovered after 9 minutes.
Caveat: from about 00:10 my test sent 5 small UDP broadcasts a second on the
LAN, which can make it more likely. The earlier two on VM 108 were without.

## Widened window, VM 109 (widen.sh: 2 s sleep with the interface lock held)
Without the fix 0 of 10 boots had a network, with it 20 of 20 (packets: 5 UDP
broadcasts a second). Both with the stock kernel, only the stack differs. In
wrun.sh the "wfix" line of 109-widened-stock.txt is wrong: that package was not
installed yet. The waiting threads without the fix are the same ones (109-2026-12-16-0011-widened-stock-waiting.txt).

## x86_64, VM 108, 2026-12-16 (x86_64-2026-12-16.txt)
Widened: 0 of 10 boots with a network without the fix, 20 of 20 with it. Same
waiting threads. Interface down/up 200 of 200 under 5000 packets/s (stack
4f510678); the same on VM 109 earlier: 200 of 200.
Review: diff read again line by line. Running handler stays listed, deleted by
the consumer thread only; unregister from inside a handler returns at once; a
waiter is added before the lock is dropped, so no lost wakeup; next handler is
read after the lock is taken again. Left: unregister with the interface lock
held (error path of creating a datalink), as before.
PR.md is ready. The branch is on 4b0b53685d; main bc482efaa7 (2026-12-16) does not
touch these files and the branch merges cleanly. Waiting for the user to approve the PR.
