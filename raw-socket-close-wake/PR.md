# ipv4, ipv6: wake readers of a raw socket on close, free it later

`ipv4_close()` and `ipv6_close()` deleted the `RawSocket` at once. A thread still blocked in `recv()` on the socket then woke up from the deleted semaphore and locked the freed socket's mutex. The kernel panicked in `ipv4_read_data()` with `acquire_spinlock(): Failed to acquire spinlock ... (value: deadbeef)`, or with `release_spinlock: lock ... was already released`.

Close now does what UDP and link sockets already do: it sets the socket's error to `EBADF` and wakes all readers under the socket's lock, so they return `EBADF`. The `RawSocket` itself stays until the protocol is deleted. `~ipv4_protocol()` and `~ipv6_protocol()` already delete it, and that happens only after the last reference to the socket is gone, so no reader can still be inside.

This merges cleanly with #1313 (wakeups in `DatagramSocket`), #1183 and #1194.

## Found by / Standard / Other systems

- Found by: `rawclose`, written for a scaling audit. One thread blocks in `recv()` on a `SOCK_RAW` socket while another closes it after 0–200 µs. The stock kernel panicked within the first rounds.
- Standard: POSIX `close()` leaves it unspecified what happens to a thread blocked on the same descriptor; returning an error instead of crashing is what every system does.
- Linux and FreeBSD keep a socket alive by reference while a reader sleeps in it. Linux wakes it through `sk_state_change`/`sk_data_ready` on shutdown; FreeBSD through `soisdisconnected()`. Haiku has the same code as RenkuOS.

## Revert plan

Revert ddb0b5ffe8. It touches only `ipv4.cpp` and `ipv6.cpp`, and nothing depends on it. A revert brings back the panic when a raw socket is closed under a blocked reader.

## How this was tested

`rawclose`: per round, a thread blocks in `recv()` on a `SOCK_RAW` socket (protocol 253) and another thread closes it after 0–200 µs. `recv()` must return within 2 s.

| Machine | main | with this change |
|---|---|---|
| x86_64 VM, 2 vCPUs | panic (`release_spinlock ... already released`; stock: `deadbeef` spinlock) | 2000, then 20000 rounds per address family: no panic. In 8 of the 20000 IPv6 rounds `recv()` stayed blocked after the close (see Known limits); all others `EBADF` |
| x86 gcc2 VM, 2 vCPUs, 32-bit | panic (`deadbeef` spinlock in `ipv4_read_data()`) | 2000, then 20000 rounds per address family: all `EBADF`, none missed, no panic |

Both modules built without warnings for x86_64 and x86 gcc2.

## Known limits

A reader can still miss the wake-up and stay blocked after the close. This is the `DatagramSocket` lost wake-up that #1313 fixes for all datagram sockets; it no longer panics. This change merges cleanly with #1313: with both, the x86_64 VM ran 20000 rounds per address family with every `recv()` returning `EBADF`, none missed, no panic.

When two threads are blocked in the same raw socket, only the first returns `EBADF`. `DatagramSocket::SocketStatus()` clears the error once it has been read, so the second thread waits again. UDP sockets behave the same way today; this change does not alter that.

Assisted-by: Claude Opus 5.5
