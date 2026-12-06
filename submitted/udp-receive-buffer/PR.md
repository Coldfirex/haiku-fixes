# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: udp: default to a 128 KB receive buffer

Target: RenkuOS/Source `main`. One commit, `udp.cpp` only (7 lines).
Branch: Coldfirex/Source `udp-receive-buffer`.

The generic socket receive buffer default is 64 KB, which holds a
single 60000-byte datagram: anything that arrives before the reader
has picked it up is dropped with ENOBUFS. This raises the UDP default
to 128 KB, unless the socket already has more. Linux defaults to about
208 KB for the same reason. SO_RCVBUF still sets any other size, within
the limits added in #971.

## How this was tested

The plain command, `iperf3 -s` and `iperf3 -c 127.0.0.1 -u -b 0` (no
other options; iperf3 picks 65495-byte datagrams on loopback), x86_64
VM, main and this change alternating, 6 runs each:

| | Main | Patched |
|---|---|---|
| Received | 7.74-8.06 Gbit/s | 10.4-10.8 Gbit/s |
| Loss | 53-57% | 40-42% |
| Sent | ~18 Gbit/s | ~18 Gbit/s |

The 64 KB buffer holds one such datagram, 128 KB holds two. The sender
is unchanged; the gain is all on the receiving side.

More sizes and machines, loopback iperf3, 10 s per test, main and this
change alternating, two runs each, receiver Gbit/s with loss in brackets:

| Test | x86_64 VM main | x86_64 VM patched | x86_gcc2 VM main | x86_gcc2 VM patched | Laptop main | Laptop patched |
|---|---|---|---|---|---|---|
| `-u -l 60000 -b 0` | 7.5-7.8 (56-59%) | 10.3-10.6 (40-41%) | 9.8 (37%) | 13.8 (16%) | 17.7 (<1%) | 17.6-17.7 (<1%) |
| `-u -l 60000 -b 8G` | 4.8-5.0 (37-40%) | 6.6 (17%) | 6.3-6.4 (20-22%) | 7.3 (8-9%) | 7.9 (<1%) | 8.0 (<1%) |
| `-u -l 60000 -b 0 -w 1M` | 18.5 (2%) | 18.3-18.6 (1-2%) | 16.2 (0.2%) | 16.1-16.3 (<0.2%) | 17.6-17.9 | 17.7 |
| `-u -l 8972 -b 0` | 2.9 (62%) | 3.0 (61-64%) | 2.6-2.9 (63-69%) | 3.3-3.5 (55-56%) | 8.0-8.1 (32%) | 8.1-8.2 (31%) |
| `-u -l 1472 -b 0` | 0.36-0.37 (77-78%) | 0.36 (79%) | 0.34-0.35 (76-78%) | 0.34-0.35 (78-79%) | 1.6 (65%) | 1.6 (65-67%) |

- The gain is where the 64 KB buffer was the limit: large datagrams with
  the default buffer. With SO_RCVBUF set by the application (`-w 1M`)
  nothing changes.
- The high loss with small datagrams and `-b 0` (unlimited rate) is the
  same before and after: the sender creates small datagrams faster than
  the receiver can process them. A larger buffer does not change the
  per-packet cost.
- The laptop (bare metal, faster CPU) reads fast enough that the 64 KB
  buffer was not the limit there.

Also tested together with the companion TCP change: 2 h loopback iperf3
soak on the x86_64 and the x86_gcc2 VM (1292 and 1293 runs) and 1 h on
the laptop (647 runs), mixed TCP and UDP tests: 0 failures, 0 panics.
VM-to-VM over virtio, main and patched on either end, both directions:
unchanged. Laptop over Wi-Fi to a VM: unchanged (UDP 50 Mbit/s: no loss,
no reordering).
