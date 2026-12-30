# Network preferences: DNS panel

PR: https://github.com/RenkuOS/Source/pull/2466 (opened ready for review 2026-12-29), branch network-prefs-dns, head 72b804fc31, base d99ace2bc2, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-29)

RenkuOS PRs, issues and main: none. Haiku master, air/OS and R5OS have the same code. #2384, #2385, #2386, #2395 and #2441 merge cleanly with it.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, old and new built from the same source. evidence/r-*: the panel through a test program (dnstest.cpp, run.sh); n-*: with the matching net_server and a DHCP server (ns.sh); a-*: the add-on in the installed Network application (app.sh; screenshots not kept here). Every fault in the PR's table shows with old and not with new, on both.

The tests ran on 04ee0cc7db; the head differs only in the commit message and the license line of the two new files. The application test ran on the head.

Reviews by the merged agent: three rounds, no blockers. Fixed from them: old-panel files shown as static, net_server's status ignored, `search` turned into `domain`, Revert errors not shown, a net_server error treated as if nothing had been saved, markers not the same as net_server's.

## Review by DruSatori (2026-12-30), answered in 72b804fc31

Revert lost the servers of a file saved by the old panel. Reproduced with 1ebb6897b6 and gone with 72b804fc31, x86_64 and x86_gcc2h, evidence/revert (old = 1ebb6897b6, new = 72b804fc31, addresses of the local network replaced). z-*: ns0.sh, with the link of the DHCP card cut. On x86_64 net_server had learned no servers; on x86_gcc2h the main card uses DHCP, so the lost servers were replaced by those of DHCP and the "No DNS servers" message shows only in n-*. Also new: messages when no servers are left and for removed invalid servers.

Two reviews by the merged agent: the first found that Revert could bring back the servers of another network (fixed: net_server updates files it wrote itself), the second found nothing. The application test was not repeated on 72b804fc31.

## Open

- A lookup with only `nameserver 0.0.0.0` failed at once in this test ("Unknown host" after 0.0 s), so the reported stall was not reproduced.
- PPP (IPCP) writes over resolv.conf without truncating it or checking the markers (by reading, on main, not part of this PR).
