# net/stack: keep the timers in a pairing heap (port of air/OS ba2792e0b2; perf-audit F8)

Owner perf-scaling (4b00da). Branch net-timer-heap 520303d17b on main f3caf70166 (author jmgasper, air/OS author
date kept; patch in this folder). Test copy net-timer-heap-3596 b169019e11 on 4e920a21cf (stock 3596 source):
the change itself is identical (diff of the two commits compared line by line).

## Problem (perf-audit README F8)

All network stack timers (TCP retransmit, delayed ACK, persist, keepalive, TIME_WAIT; ARP; IPv4/IPv6
fragment reassembly; ipv6_datagram; L2CAP) were on one unsorted list (stack/utility.cpp, sTimers under
sTimerLock). timer_thread() walked the whole list to find the next due time, and again from the head after
every timer it ran (it drops the lock to call the hook). set_timer() woke the thread for every timer due
before the earliest one. Thousands of TIME_WAIT timers (120 s each) made every wakeup an O(N) walk holding
sTimerLock while every set_timer()/cancel_timer() of every connection waited.

## History of this item

1. 2026-12-23 ~19:35: claimed; my own fix written (sorted list, utility.cpp only, branch net-timer-sorted) and
   tested on VM 108, VM 109 and the laptop (evidence/superseded-sorted-list/).
2. ~20:45: the forks check, which should have come before any code, found air/OS ba2792e0b2 (2026-11-13,
   jmgasper, airos-works/haiku#121): the same fix as a pairing heap, plus a higher timer-thread priority and an
   immediate TCP ACK. The heap is better in the worst case: my sorted list still walks past every earlier timer
   on insert, i.e. O(active connections) per short timer on a busy server.
3. USER 2026-12-23: port the air/OS heap part only (net_stack.h + utility.cpp), without the priority and TCP
   ACK changes. Lesson: run the forks check before writing code (rule check-renkuos-prs-before-fixing).

## Duplicate check (2026-12-23 22:40)

- RenkuOS open PRs touching stack/utility.cpp or headers/private/net/net_stack.h: none.
- PRs naming net_timer / timer heap / net timer: #1418 (SYN cache) and #1440 (TIME_WAIT compression,
  stacked on #1418), both janos-szenfner, draft/open: they embed a net_timer and use the API only (no
  link/list access), so they work with either layout after the usual package rebuild; #1440 lowers the
  number of TIME_WAIT timers, this makes each timer cheap: independent, they add up.
- bfs-reset's open stack PRs #1793, #1794, #1808: device_interfaces/interfaces/routes only.
- RenkuOS main: timer list unchanged (utility.cpp identical in 3365, 3596 and main f3caf70166).
- Haiku master: same unsorted list (last utility.cpp changes aa000b943f, 06017a1d5a: fifo timeouts).
- R5OS (r5-operating-system/r5os): old list in both haiku/ and distro/kernel/ trees.
- air/OS: this fix, ba2792e0b2 (ported here).
- hf IN-PROGRESS/TODO: only this claim.

## What is ported, what is not

Ported verbatim from ba2792e0b2: net_stack.h (3 heap pointers replace the list_link in net_timer),
utility.cpp (heap meld / merge-pairs / add / remove, timer_thread looks at the root only, init_timer clears
the links, set_timer/cancel_timer use the heap, due >= 1 so a due time is never mistaken for "not scheduled",
net_timer KDL command walks the heap and prints a count). Not ported: spawn of "net timer" at
B_URGENT_DISPLAY_PRIORITY (scheduling change, separate question), TCPEndpoint::DelayedAcknowledge() immediate
ACK for every second full-size segment (TCP behaviour change, needs its own packetdrill look).
Commit: author jmgasper (air/OS author date), Ported-from: airos-works/haiku ba2792e0b2... + files,
Ported-from-license: MIT, Assisted-by, Signed-off-by: same form as #1768 (I/O scheduler port from air/OS).

## Build/ABI note

net_timer grows by one pointer (16 -> 24 bytes of links on x86_64, 8 -> 12 on 32-bit). Every module that
embeds one must be built with the new header: stack, tcp, ipv4, ipv6, arp, ipv6_datagram, l2cap. All are in
the haiku package and built together, so a normal build/update is consistent. The tests swap all 7 at once.
Packaged modules that stay (udp, icmp, icmp6, unix, frames, devices, notifications, policy) do not use
net_timer or the timer calls (bfs-reset checked the sources).

## A/B + stress, x86_64, VM 108 (SSD, 2 CPUs), stock 3596, 7 modules swapped (evidence/vm108-x86_64-heap-ab-stress.txt)

One tree, base 4e920a21cf vs fix b169019e11, 0 warnings in network sources, every loaded module md5-checked
from non-packaged after its own reboot (base stack 6e23531b, fix stack 725d2db1; all md5s in the .md5 files).
tcpchurn 400 loopback conn/s, 200 s; RTT of a 1-byte ping-pong on a separate connection:

| t (s) | base conn/s | base RTT p50 / p99 | fix conn/s | fix RTT p50 / p99 |
|---|---|---|---|---|
| 20 | 360 | 60 us / 0.41 ms | 385 | 55 us / 0.17 ms |
| 60 | 272 | 1.2 ms / 4.3 ms | 383 | 61 us / 0.19 ms |
| 100 | 109 | 4.1 ms / 13.8 ms | 386 | 49 us / 0.16 ms |
| 160 | 130 | 3.2 ms / 10.3 ms | 386 | 50 us / 0.16 ms |
| 200 | 243 | 0.12 ms / 4.7 ms | 389 | 38 us / 0.13 ms |

Unpaced 4 threads: first 20 s 612 vs 1288 conn/s, then both bound by free ephemeral ports (TIME_WAIT);
RTT p50 at 60 s 15.7 ms vs 3.7 ms. stress-ng 4 x 60 s --verify: sock, sockabuse, udp, poll, sockmany passed
on both; sockfd, udp-flood, epoll, ping-sock not implemented on Haiku (skipped by stress-ng 0.21.04).
Fix soak: tcpchurn 1200 s at 400/s: 380-388 conn/s, RTT p50 52-65 us, 460801 connections. 0 panic/assert.

## A/B + stress, x86_gcc2, VM 109 (spinning disk, 2 CPUs), stock 3596, 7 modules swapped (evidence/vm109-x86_gcc2-heap-ab-stress.txt)

gcc2 build in ~/perf32/tree, 0 warnings, every loaded module md5-checked (base stack 6e360e4e, fix 8ef37158).

| t (s) | base conn/s | base RTT p50 / p99 | fix conn/s | fix RTT p50 / p99 |
|---|---|---|---|---|
| 20 | 382 | 61 us / 0.25 ms | 383 | 74 us / 0.18 ms |
| 100 | 238 | 1.7 ms / 6.2 ms | 383 | 90 us / 0.21 ms |
| 140 | 140 | 3.6 ms / 10.5 ms | 386 | 54 us / 0.18 ms |
| 200 | 196 | 2.2 ms / 4.8 ms | 386 | 63 us / 0.16 ms |

Unpaced: 820 vs 1304 conn/s first 20 s. Same stress-ng result as x86_64. Fix soak 1200 s: 370-387 conn/s,
RTT p50 50-61 us, 461793 connections (one 0.56 s max RTT in the first 120 s window, p99 there 1.8 ms; none later).
0 panic/assert. (Both VMs share the Proxmox host; no disk I/O in these tests.)

## packetdrill, x86_64, VM 110 (bfs-reset, 2026-12-23 ~21:45-22:09; hf packetdrill/evidence/heap-port-ab-vm110-2026-12-23/)

Remote mode against VM 101 (Ubuntu), 19 tests/bsd scripts per round, all 7 modules swapped and md5-checked
(the same two sets as VM 108). Stock 7 pass / 10 fail / 2 hang, fix 7 / 10 / 2: identical rc and identical
error text (numbers stripped) for all 19. Fails are known gaps (TCP_INFO, MSS 1446 vs 1460, no window
scaling, IPv4-only setup); udp_server and udp_client hang on both (bfs-reset is debugging that on stock).
0 panic/assert.

## Real hardware: laptop (Dell XPS 15 9560, i7-7700HQ 8 threads)

Stock 3596, 2026-12-23 22:12-22:51 (evidence/laptop-x86_64-heap-ab.txt). The same two 7-module sets as VM 108, each
loaded from non-packaged after its own reboot (all 6 loaded modules md5-checked).

| t (s) | base conn/s | base RTT p50 / p99 | fix conn/s | fix RTT p50 / p99 |
|---|---|---|---|---|
| 20 | 385 | 93 us / 0.31 ms | 387 | 76 us / 0.20 ms |
| 120 | 196 | 0.71 ms / 1.8 ms | 376 | 41 us / 0.18 ms |
| 140 | 179 | 2.6 ms / 6.1 ms | 389 | 19 us / 0.16 ms |
| 200 | 246 | 85 us / 1.4 ms | 390 | 18 us / 0.11 ms |

Unpaced 4 threads at 60 s: 235 vs 389 conn/s, RTT p50 18.7 ms vs 1.4 ms. 8 threads: 285-333 vs 389-556 conn/s,
RTT p50 25-35 ms vs 6.6-7.2 ms. stress-ng --sock 8 -t 60: 876 bogo ops (base) vs 39095 (fix), both passed;
--sockmany 8: 45002 vs 64519, both passed (fix printed one "connect failed: Address already in use" while
passing: out of ephemeral ports at the higher rate). 0 panic/assert. Restored: modules removed, packaged
stack 961e6f67 loaded, kernel b661f318, 2560x1600 75 Hz.

## Completeness review (port), 2026-12-23

- Heap invariants: root has heap_previous == NULL; for others heap_previous is the parent if the node is
  the parent's first child, else the left sibling: timer_heap_remove() distinguishes exactly these two
  cases. meld() requires two roots without siblings/parent: add() clears the new timer's links; merge_pairs()
  clears a/b links before melding and the pairs-stack link before the second pass; its result has no
  sibling/parent. Removing the root re-heaps its children; removing an inner node unlinks it, re-heaps its
  children and melds them into the root.
- merge_pairs is the standard two-pass (left-to-right pairing, then right-to-left meld) without recursion:
  no kernel stack growth with many timers.
- State: due > 0 = in the heap, 0 = idle, -1 = fired/running, as before; set_timer() now always takes a
  scheduled timer out before re-adding (old code kept the list position), due clamped to >= 1.
- Equal due times: not FIFO any more (heap order). Nothing in the stack relies on the order of timers due
  in the same microsecond; each hook is independent.
- timer_thread: unchanged quirk kept (other acquire_sem statuses skip the scan and wait without timeout,
  as before); hooks run unlocked, re-arming from a hook works (lock dropped, root re-read each loop).
- wait_for_timer/is_timer_active/is_timer_running unchanged; uninit_timers does not touch the heap.
- KDL net_timer: iterative walk (child, else next sibling, else climb), prints a count; read-only.
- Locks: all heap access under sTimerLock; no allocation; no new locks.
- 32/64-bit: pointers and bigtime_t only; built gcc 13 (x86_64) and gcc 2.95 (x86_gcc2), 0 warnings.
- Style: Haiku style, tabs, 80 columns (two lines over 80 in the files are untouched old lines), doc
  comments in the file's form. File headers unchanged (Haiku MIT).

## REVIEW.md pass, 2026-12-23

- §1.1/1.2: Signed-off-by and Assisted-by in the commit. §1.3: ported code: Ported-from (repo, full sha,
  files) + Ported-from-license: MIT paired; air/OS is MIT like the files' existing headers; author kept.
- §1.4/1.5: How this was tested and a summary in PR.md.
- §2: 2 files, +155/-43: normal review size.
- §3/§4: kernel network add-on in the core tree: stress run (stress-ng socket stressors + 20 min soak on both
  archs), real hardware (laptop), packetdrill compliance A/B, revert plan (single commit, git revert; the
  struct change reverts with it and the package rebuild keeps modules consistent).
- §3 Tier 1: built and run on x86_gcc2 (VM 109) and x86_64 (VM 108, VM 110, laptop).
- §9: error paths: none added (no allocation); locks: unchanged; lifetimes: timers are owned by their
  embedding objects as before (wait_for_timer before free, unchanged); widths: ok; ABI: private header,
  in-package only (see Build/ABI note); reproduction + A/B in PR.md.
- Speed (reviews-weigh-speed-costs): no workload gets slower in the tests; the per-timer cost moves from
  O(1) insert + O(N) per wakeup to O(1) insert + O(log N) per removal.

## SUBMITTED 2026-12-23 as RenkuOS/Source#1966 (Coldfirex:net-timer-heap, 520303d17b on main f3caf70166)

dupcheck.ps1 1966: no other open PR changes the same files or names the same functions.

## Review 2026-12-24

12akakor APPROVED 520303d17b (review 6493821978): checked the heap against an own model over 150k random steps,
confirmed the list of net_timer-embedding modules, merges cleanly with main, #1418 and #1440. Non-blocking:
(a) amortized cost after in-order adds -> comment-only commit e049e826ba (mine, on top of the port), pushed
fast-forward; (b) userland heap test -> left out (file-static functions, would mean refactoring the port; offered
as a follow-up); (c) sTimerTimeout not updated in set_timer -> left as in air/OS, cheap with the heap.
Reply: issuecomment-8033574341 ("Howdy!"). Needs a second approval with write access.

MERGED 2026-12-24 13:28Z as #1966 (merge 7085893467, head e049e826b). Approved by 12akakor.
