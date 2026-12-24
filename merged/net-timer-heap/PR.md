# net/stack: keep the timers in a pairing heap (airos-works/haiku#121)

All timers of the network stack share one list: TCP retransmit, delayed ACK, persist, keepalive and TIME_WAIT, ARP, and IPv4/IPv6 fragment reassembly. The list was unsorted. The "net timer" thread walked all of it on every wakeup to find the next due time, and walked it again from the start after every timer it ran. set_timer() woke the thread for every timer due before the earliest one, and every set_timer() and cancel_timer() of every connection waited for the lock meanwhile.

Every closed TCP connection keeps a timer for 120 s in TIME_WAIT, so a host that opens and closes many connections soon has tens of thousands of timers on that list. A loopback test that opens and closes 400 connections a second slowed down within a minute: the round trip time on a separate connection went from about 50 us to several ms, and the connection rate fell to a third or less.

This keeps the pending timers in an intrusive pairing heap ordered by due time. net_timer gets three pointers instead of its list link. Adding a timer is O(1), taking the earliest or removing any is O(log n) amortized, and nothing is allocated. The timer thread only looks at the earliest timer. The net_timer KDL command walks the heap and prints a count.

This is the timer part of air/OS ba2792e0b2 by jmgasper, ported as is, with jmgasper as the author. Its two other changes are left out: running the timer thread at B_URGENT_DISPLAY_PRIORITY, and TCP sending the ACK for every second full-size segment at once. Both change behaviour and would need their own review. Haiku has the same unsorted list.

Because net_timer changes size, every module that embeds one must be built with the new header: stack, tcp, ipv4, ipv6, arp, ipv6_datagram and l2cap. They are all in the haiku package and built together, so a normal build or update stays consistent. The tests below swap all seven at once.

## Found by / Standard / Other systems

Found in a scaling audit with a loopback benchmark (tcpchurn: paced connect/accept/close, plus a 1-byte ping-pong on a separate connection). No standard applies: TIME-WAIT lasting 2 MSL comes from RFC 9293, and this change does not alter it, it only makes the timers cheaper. Linux and FreeBSD keep TCP timers in timer wheels. air/OS fixed it on 2026-11-13 with this heap (airos-works/haiku#121); R5OS and Haiku still have the list.

Related, independent: #1440 compresses TIME_WAIT endpoints, so there are fewer timers. This change makes each timer cheaper. #1418 and #1440 embed a net_timer and use only the timer calls, so they work with either layout.

## Revert plan

One commit, two files (headers/private/net/net_stack.h, src/add-ons/kernel/network/stack/utility.cpp): `git revert` it. The struct goes back with it, and the next package build rebuilds the modules that embed it. No on-disk format change, no public ABI change (net_stack.h is a private header), and no merged change depends on it.

## How this was tested

All A/B runs are on the nightly build hrev60072+3596 (source 4e920a21cf), with the change applied on top of that source as b169019e11 (the same diff as this branch). Base and fix were built in the same tree, with 0 warnings in the network sources. Each set of the 7 modules was installed under /boot/system/non-packaged and loaded after its own reboot, with each loaded module checked by md5. tcpchurn kept up 400 loopback connections a second for 200 s; RTT is a 1-byte ping-pong on a separate connection.

| | stock: worst point | with this change |
|---|---|---|
| x86_64 VM (2 CPUs) | 109 conn/s, RTT median 4.1 ms, p99 13.8 ms | 383-389 conn/s, RTT median 38-61 us, p99 0.13-0.19 ms |
| x86_gcc2 VM (2 CPUs) | 140 conn/s, RTT median 3.6 ms, p99 10.5 ms | 381-386 conn/s, RTT median 54-90 us, p99 0.16-0.21 ms |
| Dell XPS 15 9560 (i7-7700HQ, 8 threads), x86_64 | 179 conn/s, RTT median 2.6 ms, p99 6.1 ms | 376-390 conn/s, RTT median 17-76 us, p99 0.10-0.20 ms |

Unpaced, with 4 threads, the first 20 s gave 612 / 820 / 1094 connections a second on stock (x86_64 VM / x86_gcc2 VM / laptop) and 1288 / 1304 / 1292 with this change. After that both run out of ephemeral ports, which TIME_WAIT holds. On the laptop, stress-ng `--sock 8 -t 60` did 876 bogo ops on stock and 39095 with this change.

**Stress, both architectures.** stress-ng 0.21.04 with 4 instances for 60 s each, `--verify`: sock, sockabuse, udp, poll and sockmany passed on stock and with this change (sockfd, udp-flood, epoll and ping-sock are not implemented on Haiku). Then a 20-minute tcpchurn soak at 400 conn/s with this change: 380-388 conn/s on x86_64 and 370-387 on x86_gcc2, RTT median 50-65 us, about 460000 connections each. No panic or assert in any syslog.

**packetdrill (x86_64 VM, remote mode against an Ubuntu peer).** The 19 tests/bsd TCP and UDP scripts, all 7 modules swapped and md5-checked. Stock and this change give identical results: 7 pass, 10 fail and 2 hang, with the same exit code and the same error text for every script. The failures are known gaps (no TCP_INFO, MSS 1446 against the script's 1460, no window scaling, IPv4-only setup), and the 2 UDP scripts hang on stock too.

## Known limits

- Timers due at the same microsecond no longer run in the order they were set; nothing in the stack depends on that order.
- A module built against the old net_stack.h must not be loaded with the new stack. That only matters for someone mixing builds by hand; package builds rebuild them together.

Ported-from: airos-works/haiku ba2792e0b2979fbbd57c5c93b1c968369bbc5e1c
Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
