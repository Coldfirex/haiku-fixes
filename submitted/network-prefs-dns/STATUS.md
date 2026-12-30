# Network preferences: DNS panel

PR: https://github.com/RenkuOS/Source/pull/2466 (opened ready for review 2026-12-29), branch network-prefs-dns, head 1ebb6897b6, base d99ace2bc2, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-29)

RenkuOS PRs, issues and main: none. Haiku master, air/OS and R5OS have the same code. #2384, #2385, #2386, #2395 and #2441 merge cleanly with it.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, old and new built from the same source. evidence/r-*: the panel through a test program (dnstest.cpp, run.sh); n-*: with the matching net_server and a DHCP server (ns.sh); a-*: the add-on in the installed Network application (app.sh; screenshots not kept here). Every fault in the PR's table shows with old and not with new, on both.

The tests ran on 04ee0cc7db; the head differs only in the commit message and the license line of the two new files. The application test ran on the head.

Reviews by the merged agent: three rounds, no blockers. Fixed from them: old-panel files shown as static, net_server's status ignored, `search` turned into `domain`, Revert errors not shown, a net_server error treated as if nothing had been saved, markers not the same as net_server's.

## Open

- A lookup with only `nameserver 0.0.0.0` failed at once in this test ("Unknown host" after 0.0 s), so the reported stall was not reproduced.
- PPP (IPCP) writes over resolv.conf without truncating it or checking the markers (by reading, on main, not part of this PR).
