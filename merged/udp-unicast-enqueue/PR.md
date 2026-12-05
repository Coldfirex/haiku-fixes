# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: udp: queue the incoming buffer itself for unicast delivery

Target: RenkuOS/Source `main`. One commit, `udp.cpp` only.

A unicast datagram is delivered to exactly one endpoint, but StoreData()
always EnqueueClone()s it and ReceiveData() then frees the original. That
is a new net_buffer (sharing the data) for every unicast and localhost
datagram.

Enqueue the buffer itself in _DemuxUnicast(), and free it there if the
socket queue is full. Broadcast delivery still clones it for each matching
socket, so ReceiveData() frees the original only for a broadcast. Whether it
was a broadcast is noted before the demux: once queued, a unicast buffer may
already have been read and freed by the receiving thread.

https://dev.haiku-os.org/ticket/18730

## How this was tested

Proxmox/QEMU VM (2 vCPUs), x86_64, iperf3 3.14 over 127.0.0.1, 10 s per
run; received rate (loss). Both builds are from the same tree.

| | Unpatched | Patched |
|---|---|---|
| 60 KB, paced 8 Gbit/s, default buffer | 5.73 Gbit/s (28%) | 6.29 Gbit/s (21%) |
| 60 KB, paced 12 Gbit/s, default buffer | 8.35 Gbit/s (30%) | 9.15 Gbit/s (24%) |
| 60 KB, flood, default buffer | 7.38 Gbit/s (51%) | 8.93 Gbit/s (40%) |
| 60 KB, flood, `-w 1M` | 13.7 Gbit/s (4.9%) | 15.0 Gbit/s (1.1%) |
| 60 KB, paced 12 Gbit/s, `-w 1M` | 11.4 Gbit/s (4.7%) | 11.6 Gbit/s (3.4%) |
| 1472 B, flood | 334-362 Mbit/s | 359-363 Mbit/s |

Correctness: 300 datagrams of 1 to 65000 bytes over 127.0.0.1 and ::1 all
intact; a full receive queue (1000 datagrams into a 64 KiB buffer, then read
back) intact; 4 threads reading one flooded socket for 5 s, no corrupt
datagram; a broadcast from another host reaching two sockets on the same
port, 20 of 20 each; no KDL.

Tested on main 4935b7ed. main has since gained two unrelated udp.cpp
changes (an ICMP error mapping and the ancillary-data protocol fix); the
diff of this commit is identical.
