# net_server: networks listed for an interface

PR: https://github.com/RenkuOS/Source/pull/2568 (opened ready for review 2026-12-30), branch net-server-saved-networks, head c6326d2700, base a9045ab247, owner "Network preferences audit" session. Replaces hold/net-server-interface-network.

## Checked for duplicates (2026-12-30)

No RenkuOS PR or issue about it. haiku/haiku and AirOS have the same code; R5OS was not checked. dupcheck.ps1 lists #2562 (own, same file, merges cleanly with this), and the issues #2544 (DNS) and #924 (dialog after Cancel), both something else. A cancelled network stays skipped here, too. Merges cleanly with main.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, same results on both. Simulated wireless card there; the laptop test below used a real one.

- evidence/old-patch-new.txt: main, only the loop corrected (the older patch from hold), and an earlier version of this change.
- evidence/final.txt: the final code, and the earlier version on the two cases it got wrong.
- test/: simwlan.cpp replaces the BNetworkDevice functions in the test builds, fakewpa.cpp records the join requests, sn.sh has the cases, build.sh builds in the VM.

Laptop (real wireless card, iaxwifi200, real wpa_supplicant), 2026-12-30: evidence/laptop-wifi.txt, test/laptop/. Three rounds, network names and addresses replaced. The "(null)" error is at every start without the change and never with it; the join request is the same in all 32 alternating starts of round 3 (address contents not compared). Failed joins: 4 of 29 with the change (3 firmware load failures, 1 timeout with the dialog), 1 of 23 without (firmware load failure). The timeout was seen once, cause not known.

Automated review by DruSatori, 2026-12-30: pass, one minor note (the name check also covers saved networks with a MAC address); described in the PR text, code unchanged.

Review: merged agent, no blockers. Fixed after it: the scan hint could beat a listed network; a listed MAC address could join a network of another name; an unsaved WEP network was taken for an open one. The WEP fix came out of the re-review; it was tested and reviewed again, which corrected a sentence of the PR text about the wpa_supplicant.

## Open

- Not tested: an open network on a real card, two saved networks in range on a real card, the scan hint, arm64, riscv64.
- Seen on the laptop, not looked into, also without the change: iaxwifi200 sometimes cannot load its firmware ("could not load firmware, -2147483637", which is B_WOULD_BLOCK) when the card is switched off and on within seconds. After `ifconfig --delete` of the DHCP address, DHCP gets no answer until a restart, with the unchanged net_server too.
- Question from the review, not checked, older than this change: a block with only `network` lines and no `address` may never bring the interface up.
- Other known limits are in the PR.
