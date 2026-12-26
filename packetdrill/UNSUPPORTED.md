# packetdrill tests/bsd on RenkuOS: why each failing script fails

State on nightly hrev60072+3596 (built 2026-12-22), x86_64, remote mode
(VM 110 client, Ubuntu wire server), stock network stack. Same result in
two runs on 2026-12-23; 32-bit behaved the same in earlier runs. Details
and history: STATUS (search for the script name).

7 of 19 pass: fast_retransmit/fr-4pkt-sack-bsd, listen/* (5), udp/udp_bug.

| Script | Result | Why | Kind |
|---|---|---|---|
| ack_processing/tcp_dup_acks | fail | no getsockopt(TCP_INFO) | feature gap (TODO.md) |
| ack_processing/tcp_partial_ack | fail | no getsockopt(TCP_INFO) | feature gap (TODO.md) |
| blocking/blocking-accept | fail | 1446-byte segments: the VM's virtio NIC reports MTU 1486; the script expects MSS 1460 | test setup |
| blocking/blocking-read | fail | the script injects one 2000-byte segment; the wire server's NIC has MTU 1500, so its write fails ("writev: Message too long" in the server log) and packetdrill reports only "(null)" | test setup |
| close/close-fin | fail | window 255 where the script expects FreeBSD's 1026 (65535 buffer, wscale 7) | FreeBSD value in the script |
| close/close-read-data-fin | fail | same window value | FreeBSD value in the script |
| close/close-unread-data-rst | fail | same window value | FreeBSD value in the script |
| icmp/icmp-all-types | fail | same window value | FreeBSD value in the script |
| icmp/icmpv6-ra | fail, hang | fails with IPv4 addresses on the command line; with the IPv6 defaults the client hangs (2 of 2, 2026-12-25), cause not known yet | open |
| initial_window/iw10-base-case | fail | MSS 1446 (above), and RenkuOS uses the RFC 3390 initial window (3 segments), not IW10 (RFC 6928) | tuning, not a bug |
| udp/udp_client | hang | the datagram leaves with source 0.0.0.0: the route takes the interface's unconfigured first address (RFC 1122 3.2.1.3); passes with PR #1794 | RenkuOS bug, fix open (#1794) |
| udp/udp_server | hang | packetdrill wire-mode limitation: the client fills the reply port from live_connect_port (8080) while the server waits on its ephemeral port, so any client OS hangs (2026-12-23 04:46 capture); after a hang the wire server cannot bind until it is killed with SIGKILL | packetdrill, not RenkuOS |

Running the suite: restart the wire server with SIGKILL (SIGTERM deadlocks
packetdrill), check it listens on 8081 before every script, give each run a
fresh --bind_port, and run udp_client last. Script:
evidence/stock-baseline-3596-vm110-2026-12-23/pdnt2.sh.
