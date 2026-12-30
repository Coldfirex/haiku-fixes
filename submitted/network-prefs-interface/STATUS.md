# Network preferences: interface settings and typed edits

PR: https://github.com/RenkuOS/Source/pull/2486 (opened ready for review 2026-12-29), branch network-prefs-interface, head d6182a489e, base 7d5f9c4e8d, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-29)

The changed files of all open RenkuOS PRs: only #2466, #2479 and #1279 touch the network settings, and none covers this. dupcheck.ps1 lists nothing. No open issue found. Merges cleanly with main, #2466 and #2479.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, same results on both. evidence/iftest.cpp shows the real InterfaceAddressView, built old and new, with the running net_server; evidence/a-*: its output.

| | old | new |
|---|---|---|
| address applied, interface down | `disabled` and `network` lost | kept |
| address applied, interface enabled before | `network` lost | `network` kept, interface stays up |
| interface down/up while typing | text, mode and focus replaced | kept |
| 192.168.1.5:80 style, 1.1, octal, hex | saved | refused |

- A first version kept `disabled` always. net_server would then have taken down an interface that the user had just enabled, so it is now removed when the interface is up.
- The audit also said that "Disabled" for IPv6 opens again as Static with the link-local address. That is wrong: the old build shows Disabled, as an empty address comes first. The change for it was removed.
- In the first two runs the new application was started with the installed add-ons. InterfaceAddressView is larger now and the add-ons allocate it, so that part was void. In the last run both add-ons were built from the same source as the application.

Reviews: merged agent (no blockers; the IPv6 zone was its finding and is fixed), then the changes only (no findings).

## Open

- Known limits are in the PR. The Revert button belongs to the next group of the audit.
