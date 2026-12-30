# Network preferences: services and hostname panels

PR: https://github.com/RenkuOS/Source/pull/2529 (opened ready for review 2026-12-30), branch network-prefs-revert, head 2d8d5c3811, base 71602b966f, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-30)

dupcheck.ps1 lists nothing. #1279 touches only the vpn add-on. #1310 (merged) added the parsing of `disabled` that this uses. Nothing in haiku/haiku or the AirOS fork. Merges cleanly with main (with #2486 in it), #2466 and #2479.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, same results on both. evidence/svctest.cpp shows the real window with the add-ons, built old and new, with the running net_server.

- evidence/a-*: the committed code. `nouser` makes the creation of the sshd user fail; the unnamed run has parts A to I.
- evidence/ssh-and-list-*: the SSH port and the state in the list. Made with the same code except for the wording of the hostname alert.

Not bugs, although the audit said so:
- FTP and Telnet do start when a connection comes in; net_server needs no change.
- The state in the list was never out of date in 40 clicks per build. A delayed second refresh was written and removed again.

Two earlier runs of the whole test were void (test program without its icons; a test that left the machine without its sshd user, so SSH stayed off and the run could not be read).

Review: merged agent, no blockers; the reworded commit message and the 253 characters in the alert are from it. Only the alert text changed after the review.

## Open

- Known limits are in the PR.
- The dialup and dnsclient add-ons have the same unguarded destructor. Harmless today.
