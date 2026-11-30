# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: udp: cheaper localhost datagrams (#18730)

Target: RenkuOS/Source `main`. Two commits, `udp.cpp` only, in this order:

1. `udp: queue the incoming buffer itself for unicast delivery`
2. `udp: skip the software checksum on loopback routes`

The order matters: the second makes the sender cheaper, and without the
first the receive side then cannot keep up with a flood (see below).

https://dev.haiku-os.org/ticket/18730

## 1. Queue the incoming buffer itself for unicast delivery

A unicast datagram is delivered to exactly one endpoint, but StoreData()
always EnqueueClone()s it and ReceiveData() then frees the original. That
is a new net_buffer (sharing the data) for every unicast and localhost
datagram. Enqueue the buffer itself in _DemuxUnicast(), and free it there if
the socket queue is full. Broadcast delivery still clones it for each
matching socket, so ReceiveData() frees the original only for a broadcast.
Whether it was a broadcast is noted before the demux: once queued, a unicast
buffer may already have been read and freed by the receiving thread.

## 2. Skip the software checksum on loopback routes

SendRoutedData() always walks the whole datagram to compute the UDP
checksum and then sets NET_BUFFER_L4_CHECKSUM_VALID. On a loopback route the
packet never leaves the host, and Deframe() does not verify the checksum when
that flag is set. If the route's interface has IFF_LOOPBACK, leave the
checksum field at 0 and only set the flag. A raw socket or capture on the
loopback interface sees a zero checksum, which IPv4 allows and IPv6 does not.

## How this was tested

Proxmox/QEMU VM (2 vCPUs), x86_64; one sender and one receiver thread over
127.0.0.1. All four builds are from the same tree.

| | Unpatched | 1 only | 2 only | 1 + 2 |
|---|---|---|---|---|
| Paced 1500 MB/s, 60 KB: CPU idle | 28.5% | 30.9% | 49.9% | 54.6% |
| Flood, 60 KB: sent / received MB/s | 1999 / 1958 | 2011 / 1994 | 1563 / 194 | 3954 / ~1700 |
| Flood, 1472 B: received MB/s | 49.7 | 61 | 44 | 56 |

At a fixed rate both together nearly halve the CPU used (71% to 45%). Under
an unlimited flood of 60 KB datagrams they deliver about 12% less than
unpatched: the sender is twice as fast and still outruns the receiver a
little. With the checksum change alone, the receive side livelocks (most of
the time goes into allocating and dropping buffers), which is why the
first commit comes first.

Correctness, on every build: 300 datagrams of 1 to 65000 bytes over
127.0.0.1 and ::1 all intact; a full receive queue (1000 datagrams into a
64 KiB buffer, then read back) intact; 4 threads reading one flooded socket
for 5 s, no corrupt datagram; a broadcast from another host reaching two
sockets on the same port, 20 of 20 each; no KDL.

Not tested: iperf3 itself (not available on the test system).
