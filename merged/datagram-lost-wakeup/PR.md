# net: wake a datagram reader that has not blocked yet

`DatagramSocket::_Wait()` unlocks the socket lock and then blocks on the socket's semaphore, while `_NotifyOneReader()` released that semaphore with `B_RELEASE_IF_WAITING_ONLY`. A datagram queued between the unlock and the block woke nobody: the reader slept with the datagram in its queue until its receive timeout ran out, or the next datagram came, or forever. `WakeAll()` had the same window with `B_RELEASE_ALL`, so a `recv()` could stay blocked on a socket being closed. This affects every UDP, raw IPv4/IPv6 and link socket, and local request/response traffic most, since the answer comes back from another CPU right inside the window.

The fix counts the readers about to wait, under the lock, as the stack's own fifo in `utility.cpp` already does, and releases the semaphore once per counted reader. A wait that ends without being woken (timeout, signal, non-blocking read) uncounts itself. `NotifyOne()` now takes the lock to read the count, and `UdpEndpoint::Close()` calls `WakeAll()` under it, as `LinkProtocol` already did.

What I am unsure about: a reader whose wait failed while a release for it was already pending leaves that release behind; it wakes a later reader once, who finds the queue empty and waits again. I think that is harmless (the dequeue loop re-checks), but say so if you would rather drain it.

## Found by / Standard / Other systems

- Found by: a scaling benchmark whose UDP ping-pong threads hung for good in `recv()` with the datagram queued (netstat's Recv-Q is no help: the stack always reports 0 there). A dedicated test, `udploss`, then showed it with a single thread: a timed-out receive whose datagram turns up later is a missed wakeup.
- Standard: POSIX `recv()`: "If no messages are available at the socket and O_NONBLOCK is not set on the socket's file descriptor, recv() shall block until a message arrives". Here it kept blocking after the message arrived.
- Linux checks for data after registering on the socket's wait queue (`__skb_wait_for_more_packets()`: `prepare_to_wait_exclusive()`, then re-check the queue), so a wakeup between check and sleep is not lost. FreeBSD sleeps with `sbwait()` -> `msleep()` on the socket buffer lock, which drops the lock atomically with going to sleep. Haiku has the same code as RenkuOS (unchanged since 2010).

## Revert plan

Revert 6fbdc854a5 (two files: `headers/private/net/ProtocolUtilities.h`, `src/add-ons/kernel/network/protocols/udp/udp.cpp`). The header is included only by the network stack and protocol modules, which are built and shipped together in the haiku package; no public ABI. Nothing depends on the commit.

## How this was tested

Two small test programs (I can attach their sources): `udploss` (N threads, each a UDP socket connected to itself on 127.0.0.1, sends one datagram and receives it with a 1 s timeout; optional non-blocking mode polls with `MSG_DONTWAIT`) and `closewake` (a thread blocks in `recv()`, another closes the socket after 0-200 us; `recv()` must return).

Receive timeouts in 30 s at 1/2/4/8 threads (each one a 1-second stall):

| Machine | before | after |
|---|---|---|
| Laptop i7-7700HQ, 8 threads (stock RenkuOS nightly built 2026-12-08, `uname` hrev60072+2027: a build number, not a date; vs. main kernel and net modules + patch) | 6 / 9 / 15 / 9 | 0 / 0 / 0 / 0 |
| x86_64 VM, 2 vCPUs (main kernel and modules, without vs. with) | 13 / 34 / 84 / 155 | 0 / 0 / 0 / 0 |
| x86 gcc2 VM, 2 vCPUs, 32-bit (same) | 5 / 31 / 86 / 171 | 0 / 0 / 0 / 0 |

96% of the timed-out datagrams arrived later, i.e. had been queued all along. Round trips at 1 thread on the laptop: 2.87M -> 3.60M in 30 s. Non-blocking receive: unchanged.

`closewake`: the stock kernels missed one close in 3000 rounds on both VMs; patched, none in 23000 rounds per machine.

Soak, laptop and 32-bit VM: 10 minutes of `udploss` at 8 threads blocking plus 4 threads non-blocking, with 20000 `closewake` rounds alongside: no timeout, no missed close, no panic. The x86_64 VM ran the same soak (blocking only) with the first revision of this patch, which differed only in leaving the count of a failed wait; the second revision was then tested on the laptop and the 32-bit VM.

## Known limits

- Raw sockets: `ipv4_close()` / `ipv6_close()` delete the `RawSocket` at once; a reader still blocked in its `recv()` would then use freed memory. Pre-existing and separate; not changed here.
- `ControlPipe::CancelQueuedTransfers()` in the USB bus manager also releases with `B_RELEASE_IF_WAITING_ONLY`, but there it is deliberate (no stale count when no request is in flight); not changed.

Assisted-by: Claude Opus 5.5
