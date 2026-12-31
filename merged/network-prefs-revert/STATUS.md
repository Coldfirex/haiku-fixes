# Network preferences: services panels

PR: https://github.com/RenkuOS/Source/pull/2529 (opened ready for review 2026-12-30), branch network-prefs-revert, head 6a1edf490b (two commits), base 71602b966f, owner "Network preferences audit" session. MERGED 2026-12-31 (72fde7bc).

## Checked for duplicates (2026-12-30)

dupcheck.ps1 lists nothing. #1279 touches only the vpn add-on. #1310 (merged) added the parsing of `disabled` that this uses. Nothing in haiku/haiku or the AirOS fork. Merges cleanly with main (with #2486 in it), #2466 and #2479.

## Review by DruSatori (2026-12-30, on 2d8d5c3811): changes requested, scope only

No bugs found. Done the same day, without any change to the code:
- The hostname panel (HostnameView) is taken out. It has its own PR now, #2561.
- The guards in the destructors are a commit of their own (6a1edf490b).

The results below are from 2d8d5c3811, with the hostname part in it. 6a1edf490b was then built and tested without it on both architectures, with the same results: parts A to H and SSH (evidence/separate-*), and the start of the application (evidence/start-*; "still running: 0" there is a wrong search pattern in start.sh, the window count and exit code are what counts). The missing sshd user and the 40 clicks were not repeated.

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
