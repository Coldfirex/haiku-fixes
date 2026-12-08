# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: tcp: grow the send buffer with the connection

Target: RenkuOS/Source `main`. 1 commit(s), 2 files changed, 66 insertions(+), 2 deletions(-).
Branch: Coldfirex/Source `tcp-send-autosize`. Part of the stress-ng batch.

### tcp: grow the send buffer with the connection

Everything in flight stays in the send queue until it is acknowledged, so the queue's size bounds the data in flight. It was fixed at the socket default of 64 KiB unless the application set SO_SNDBUF, which caps a bulk sender at 64 KiB per round trip: 13 Mbit/s at 40 ms, 7.5 Mbit/s at 70 ms, however fast the path. hrev57910 made the receive side grow with the connection; this is the send side (Haiku ticket 15886).

On an acknowledgment, double the send buffer when it is what limited the connection: the data in flight filled most of it, while both the congestion window and the peer's window would have allowed more. At most once per round trip, up to 4 MiB, and not under memory pressure. A larger limit costs nothing by itself; the queue only holds what the application has written. SO_SNDBUF turns it off, and a connection accepted from a listening socket keeps that choice.


## How this was tested

Bulk TCP upload (netperf/iperf3) on the laptop and both VMs: the send buffer now grows past 64 KiB, so a fast path is no longer limited to 64 KiB per round trip (Haiku #15886). Setting SO_SNDBUF still turns growth off.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
