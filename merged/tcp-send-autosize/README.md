# tcp: grow the send buffer with the connection

Commit message(s), which give the problem, the stress-ng test, POSIX and Linux/FreeBSD behaviour, and the test evidence:

## tcp: grow the send buffer with the connection

Everything in flight stays in the send queue until it is acknowledged, so
the queue's size bounds the data in flight. It was fixed at the socket
default of 64 KiB unless the application set SO_SNDBUF, which caps a bulk
sender at 64 KiB per round trip: 13 Mbit/s at 40 ms, 7.5 Mbit/s at 70 ms,
however fast the path. hrev57910 made the receive side grow with the
connection; this is the send side (Haiku ticket 15886).

On an acknowledgment, double the send buffer when it is what limited the
connection: the data in flight filled most of it, while both the
congestion window and the peer's window would have allowed more. At most
once per round trip, up to 4 MiB, and not under memory pressure. A larger
limit costs nothing by itself; the queue only holds what the application
has written. SO_SNDBUF turns it off, and a connection accepted from a
listening socket keeps that choice.


