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
| blocking/blocking-read | fail | "error handling packet: (null)" | not looked at yet |
| close/close-fin | fail | window 255 where the script expects FreeBSD's 1026 (65535 buffer, wscale 7) | FreeBSD value in the script |
| close/close-read-data-fin | fail | same window value | FreeBSD value in the script |
| close/close-unread-data-rst | fail | same window value | FreeBSD value in the script |
| icmp/icmp-all-types | fail | same window value | FreeBSD value in the script |
| icmp/icmpv6-ra | fail | needs IPv6 addresses; packetdrill also has no router_advertisement type | test setup / packetdrill |
| initial_window/iw10-base-case | fail | MSS 1446 (above), and RenkuOS uses the RFC 3390 initial window (3 segments), not IW10 (RFC 6928) | tuning, not a bug |
| udp/udp_client | hang | client hangs before its first event; its SIGTERM handler deadlocks; also with a stock module (2026-12-22) | open (F8 in STATUS) |
| udp/udp_server | hang | hangs on its own too (seen when it ran before udp_client, 2026-12-23); after a hang the wire server cannot bind until it is killed with SIGKILL | open |

Running the suite: restart the wire server with SIGKILL (SIGTERM deadlocks
packetdrill), check it listens on 8081 before every script, give each run a
fresh --bind_port, and run udp_client last. Script:
evidence/stock-baseline-3596-vm110-2026-12-23/pdnt2.sh.
