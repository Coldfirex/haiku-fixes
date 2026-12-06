# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: tcp: fix window update handling, short delayed ACK on local routes

Target: RenkuOS/Source `main`. Four commits, `TCPEndpoint.cpp` and
`tcp.h` only (22 insertions, 7 deletions).
Branch: Coldfirex/Source `tcp-local-throughput`.

Loopback TCP with larger socket buffers ran far below what the machine
can do, and unevenly: on the x86_64 VM, `iperf3 -w 512K` gave about
5 Gbit/s while `-w 256K` and `-w 2M` gave 11-13. These four commits fix
that. Each can be read on its own; the first three are bug fixes, the
last is the change that removes the stall.

1. **tcp: don't count window updates as duplicate acknowledgements.**
   `_Receive()` stored the new window in `fSendWindow` before the
   duplicate-ACK check compared against it, so the "window unchanged"
   condition always held and pure window updates counted as duplicate
   ACKs (three trigger a fast retransmit). RFC 5681 counts an ACK as
   duplicate only if the window is unchanged. The bug is in Haiku too.
2. **tcp: send a window update once the window opens by one MSS.**
   RFC 1122 4.2.3.3 says min(RCV.BUFF/2, MSS); the code used twice the
   MSS, which on loopback (64 KB MSS) is 128 KB.
3. **tcp: no wrapped window in the read-side window update check.** When
   the peer is at or past the advertised edge, `fReceiveMaxAdvertised -
   fReceiveNext` wrapped to nearly 4 GB and the update after a read was
   skipped. The old special case covered only `== edge + 1`. Also in
   Haiku.
4. **tcp: short delayed acknowledgement timeout on local routes.** On a
   local route the delayed ACK still waited 100 ms. On loopback a full
   segment carries 65483 bytes against a 65495-byte MSS (timestamps), so
   the receiver ACKs only every third segment at once and the rest of a
   burst waits for the timer, while a sender blocked on its full send
   buffer (iperf3 `-w` sets SO_SNDBUF too) idles. Use 500 us on local
   routes; other routes keep 100 ms, and the immediate ACK every second
   segment is unchanged. (Acknowledging on every read also removes the
   stall, but sends about 1.9 ACKs per segment and caps large windows;
   this sends about 0.7.)

## How this was tested

Loopback iperf3, 10 s per test, main and this change alternating, two
runs each, receiver Gbit/s:

| Test | x86_64 VM main | x86_64 VM patched | x86_gcc2 VM main | x86_gcc2 VM patched | Laptop main | Laptop patched |
|---|---|---|---|---|---|---|
| default buffers | 4.9-5.2 | 5.1 | 4.4 | 4.5-4.8 | 10.3-10.4 | 10.3-10.4 |
| `-l 1M` | 5.7-5.9 | 5.4-5.7 | 5.3 | 5.3 | 12.7-12.8 | 12.2-13.1 |
| `-w 256K` | 11.4-11.6 | 12.1-13.2 | 11.1-12.4 | 13.3 | 14.3-14.5 | 14.4-14.5 |
| `-w 512K` | 5.1 | 11.2-13.7 | 12.0-12.2 | 13.3-13.4 | 14.4 | 14.3-14.5 |
| `-w 1M` | 10.0-10.1 | 12.0-13.7 | 12.1-12.2 | 13.2-13.3 | 13.0-14.1 | 14.3-14.5 |
| `-w 2M` | 12.4-12.9 | 12.8-13.7 | 12.4 | 13.3 | 14.2-14.5 | 14.2-14.5 |
| `-P 2` | 5.5-5.8 | 5.2-5.9 | 5.1-5.3 | 5.6-5.8 | 9.6-9.8 | 9.6-9.7 |

- The x86_64 VM stalled at 512K on main; patched, every window size runs
  at 12-14 Gbit/s on both VMs.
- The laptop (bare metal, faster CPU) did not hit the stall on main, and
  is unchanged.
- Default buffers are CPU-bound at about 5 Gbit/s on the VMs before and
  after.
- Measured with the two companion UDP changes applied as well; they do
  not touch TCP.

Stability (all six changes together): 2 h loopback iperf3 soak on the
x86_64 and the x86_gcc2 VM (1292 and 1293 runs) and 1 h on the laptop
(647 runs), mixed tests including `-R`, `--bidir`, `-P 4` and windows from
default to 1M: 0 failures, 0 panics. VM-to-VM over virtio, main and
patched on either end, both directions: unchanged (~330 Mbit/s, bound by
the virtual NIC). Laptop over Wi-Fi to a VM: unchanged (~100 Mbit/s).

Tested on main 47ac8a0f0; rebased onto 0f0692116 without conflicts
(nothing in between touches tcp/ or udp/).
