## Summary

Opening many connections at once over Wi-Fi makes some of them fail right away: with 400 `connect()` calls at once on a laptop, 36 to 42 returned `ENOBUFS` ("No buffer space available"). A torrent client starting up is one way to get there.

The send queue of the network card holds 50 packets. When it is full, the first SYN cannot be queued, and `TCPEndpoint::Connect()` closed the connection and returned the error, although the queue is usually empty again a moment later.

With this change a SYN that could not be queued counts as lost. The connection stays open and the existing retransmit timer sends the SYN again after a second. This covers `ENOBUFS`, `B_NO_MEMORY` and `B_WOULD_BLOCK`; any other error is still returned at once. Linux and FreeBSD also keep the connection and leave it to the timer when the queue is full.

`Connect()` now also sets the retransmit timeout back to one second. A socket that is used for a second `connect()` kept the timeout its first attempt had backed off to, up to a minute, so a lost SYN would have been repeated that much later.

#124 by @rainygirl proposed the same handling of the failed SYN. Its author closed it the same day, without comments.

## Revert plan

Revert the commit. It changes one function in one file, and no interface, file format or setting depends on it.

## How this was tested

The test program keeps hundreds of slow two-way TCP connections to a Linux machine, sends UDP beside them, writes what it receives at random offsets into a file on BFS, and checks the data on both ends. Base system hrev60072+4281 (built 2026-12-25), TCP module from main a9d43d758f with this change, adapted in one line to the older network stack.

- **Laptop, x86_64, Wi-Fi, 400 connects at once, 3 rounds:** no error in any round; 19 to 21 connects per round took about one second, the others less than half a second. With the stock module 41, 42 and 36 of 400 failed.
- **Laptop, 450 incoming connections, 3 rounds:** all finished on both ends.
- **Laptop, 65 minutes of load:** 2345 connections, 14 GB in each direction, no data errors and no stalls. This run used an earlier version of the change, without the timeout reset, and the TCP code of hrev60072+4281 plus #2422.
- **VMs, x86_64 and x86_gcc2h, 2080 and 2077 outgoing and 980 incoming connections:** no errors or stalls.
- **VMs, both architectures, 10 minutes with 1 % packet loss and added delay:** 978 connections on each, no errors or stalls, checkfs clean afterwards.
- **Second `connect()` on the same socket, both architectures:** after a first attempt that had backed off, a lost SYN was repeated so that the answer came after 2 seconds. Without the timeout reset it took 8 seconds.

Programs and logs: https://github.com/Coldfirex/haiku-fixes/tree/main/submitted/tcp-connect-send-queue-full

## Known limits

- A `connect()` whose SYN could not be queued takes about a second longer, instead of failing.
- If a repeated SYN fails with a hard error, such as the interface going down, the error is still ignored, as on main for every repeated SYN. A blocking `connect()` then ends with a timeout after 75 seconds. Found by reading, not reproduced.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
