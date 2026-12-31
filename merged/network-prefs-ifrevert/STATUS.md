# Network preferences: Revert in the IPv4 and IPv6 panels

state: merged (RenkuOS PR 2538, merge a7ddfa37, 2026-12-31 UTC)

PR: https://github.com/RenkuOS/Source/pull/2538 (opened ready for review 2026-12-30), branch network-prefs-ifrevert, head 2a9d8a985f, base fdd082bfba, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-30)

dupcheck.ps1 lists nothing related. haiku/haiku and the AirOS fork have the same Revert code, without a fix. Merges cleanly with main, #2466, #2479 and #2529.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, same results on both. evidence/revtest.cpp shows the real window with the IPv4 and IPv6 add-ons, built old and new, with the running net_server. evidence/a-*: the committed code, parts A to I (G to I on tun/0).

With the old build, Revert did nothing without saved settings, IPv4 kept its changed address if the IPv6 panel was opened later, and an MTU saved in the meantime was lost. Typed text still does not enable Revert.

Review: merged agent, three rounds, no blockers. From it: IPv4 on a tunnel must not become automatic after Revert, and changing only IPv6 there must not save automatic configuration for IPv4. Only the commit message changed after the last round.

## Open

- Known limits are in the PR.
- By reading only: net_server adds a default route when the saved gateway is not empty, but never removes one. Going back to a static address without a gateway leaves the newer route in place.
