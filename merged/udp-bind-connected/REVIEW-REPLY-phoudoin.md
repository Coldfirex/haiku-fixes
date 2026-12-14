Howdy!

Good question. I checked iperf3 before answering:

- **iperf3 never sets `SO_REUSEPORT`, on any platform.** `netannounce()` (src/net.c) sets only `SO_REUSEADDR`, with no `#ifdef`, on every listener, including the fresh one `iperf_udp_accept()` creates after it connects the old listener to the client. `SO_REUSEPORT` appears nowhere in `iperf_udp.c`, `net.c` or `configure.ac`, so the Haiku build isn't leaving anything out.
- **On Linux this sequence works with `SO_REUSEADDR` alone.** UDP allows two sockets on the same address and port when both have `SO_REUSEADDR` set (`udp_lib_lport_inuse()`). A later `connect()` of a UDP socket doesn't check the port for conflicts again.
- **On RenkuOS the `bind()` already worked; the failure was in `connect()`.** `connect()` rebinds the socket from the wildcard to the specific local address, and `_Bind()` then found the first, already-connected socket on that address and asked for `SO_REUSEPORT` on both. That is the only check this PR relaxes. Unconnected duplicates still need `SO_REUSEPORT`, and after the review here, so do two sockets connected to the same peer.
- **esnet/iperf#472** is about stacks where `SO_REUSEADDR` doesn't allow the second UDP `bind()` at all (NetX, and Cygwin in #489). It was closed without a code change, and iperf3 still relies on `SO_REUSEADDR`. RenkuOS isn't in that group: the second bind succeeds both before and after this change.

So I think the stack was the right place for the fix. Matching Linux on the connected case is what lets the unmodified iperf3 run `-u -P N`.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
