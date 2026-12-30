state: merged (RenkuOS PR 2441, merge 00f624be, 2026-12-30 UTC)

# net_server: no 60 s pause while looking for an address

PR: https://github.com/RenkuOS/Source/pull/2441 (ready for review since 2026-12-29), branch dhcp-retry-backoff, head 32bf4413c8, base 2b1ab1a2f1, owner usb-nic.

## Checked for duplicates (2026-12-29)

RenkuOS PRs, issues and main: none. Haiku master and air/OS have the same code. #2384, #2385, #2386 and #2395 merge cleanly with it.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, only net_server replaced, old and new built from the same source.
A scripted DHCP server (evidence/dhcpd2.pl) logged each request; the logs are evidence/dhs-<bits>-<case>-<version>.txt.

| Case | Old | New |
|---|---|---|
| silent for 28 s | address after 75.7 s | after 31.7 s |
| none (never answers) | nothing sent from 15.75 to 75.7 s | also at 31.75 and 63.75 s, new round from 64 s |
| noack (offer, never confirmed) | asks for the same address until the end | new DISCOVER at 64 and 128 s |
| renew (silent once the lease is given) | | same times as old |

AutoconfigPolicyTest passes on both architectures. The client's own syslog lines were not captured (the log files were empty).

Review by the merged agent: no blockers. It found that the first version still went from REQUESTING to REBINDING without an address; fixed before the PR.

## Open

Not tested on real network cards. The first requests on the laptop's network get no answer because the switch passes normal traffic only about 30 s after link up (evidence/frames-after-link-up.txt).
