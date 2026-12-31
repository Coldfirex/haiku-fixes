# net_server: disabled interfaces

PR: https://github.com/RenkuOS/Source/pull/2562 (MERGED 2026-12-31, merge 121518c814), branch net-server-disabled, head 1cbe079fb6, base 710fed6998, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-30)

No RenkuOS PR or issue about it. haiku/haiku, R5OS and AirOS have the same code. dupcheck.ps1 lists #2544 and #924, both something else. Merges cleanly with main.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, same results on both.

- evidence/final.txt: the final code (1f580745f5; only a comment changed after it). `prevf` and `newf` are test builds in which giving the settings of a missing device to another one fails; `prevf` is an earlier version of this change with the fault described below.
- evidence/old-and-new-restarts.txt: real restarts with the old net_server and an earlier version of this change. old-missing-card.txt: a disabled interface and a missing card. old-and-new-plugged-in.txt: USB adapter plugged in; its 32-bit part ended early because of the usb_ecm lockup.
- evidence/loop.txt: 30 rounds of plugging in, old and new.

An earlier version remembered the settings as given away even when that had failed. Found by the 32-bit run, fixed before the PR.

An adapter that is plugged in later can get the same address as another interface: seen with the first version. With both already up, setting the address failed on the second one ("Setting address failed"). The reason was not looked into.

Review: merged agent, no blockers; re-reviewed after each change to the code.

## Open

- Known limits are in the PR.
- The `network` half of the finding (reads `name` and `mac` from the wrong message) is not part of this, see submitted/net-server-saved-networks (#2568).
- The usb_ecm lockup is in IN-PROGRESS.md.
