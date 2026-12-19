Title: network/stack: don't hold the receive lock while a handler runs
Branch: net-receive-lock-order

Sometimes the system has no network after a boot, and it stays that way until the next boot. Two threads wait for each other:

- The consumer thread of the device calls the receive handlers with the device interface's `receive_lock` held. IPv4 then needs the lock of the interface (`AddressForDestination()`).
- The first request for another address family on that interface, usually SLAAC or DHCPv6 asking for the IPv6 address, holds the lock of the interface in `CreateDomainDatalinkIfNeeded()`. The datalink protocols it creates register their receive handlers, which needs `receive_lock`.

It only happens when a packet arrives at that moment.

Now `receive_lock` only protects the list of handlers, and is not held while a handler runs. A handler that is unregistered while it runs stays in the list until it has returned. `unregister_device_handler()` waits for that, as before, so its cookie can still be freed afterwards, but it no longer holds the stack's lock of the interface list (`sLock`) while it waits.

Not changed: if creating a datalink fails, handlers are unregistered with the lock of the interface held. That can still wait for a handler that needs the same lock.

## Found by / Other systems

- **Found by:** three boots of an x86_64 VM that stayed without a network (nightly hrev60072+2732, built 2026-12-13, once with an unrelated test kernel). The kernel debugger showed the two threads and the locks they held.
- **Other systems:** Haiku master, air/OS and R5OS take the locks in the same order (checked 2026-12-15). Linux does not hold a lock that registering needs while it calls a packet handler: the list is protected by RCU, and `dev_remove_pack()` waits until no handler is running anymore.

## Revert plan

Revert the commit. Nothing depends on it; the boot without a network can then happen again.

## How this was tested

The window is short: 30 of 30 normal boots had a network with and without the fix. For these boots, both network stacks were therefore changed to sleep for 2 seconds where the lock of the interface is held, with 5 small broadcast packets a second on the network. The sleep is not in this PR.

| Boots that had a network | without the fix | with the fix |
|---|---|---|
| x86 gcc2 VM | 0 of 10 | 20 of 20 |
| x86_64 VM | 0 of 10 | 20 of 20 |

- The kernel debugger showed the same waiting threads without the fix as in the boots where it was found.
- Without the sleep, with the fix, both VMs: the interface was taken down and up 200 times with IPv4 and IPv6 addresses while packets arrived; no hang, and the network worked afterwards.
- Builds without warnings in the changed files on x86 gcc2 and x86_64.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
