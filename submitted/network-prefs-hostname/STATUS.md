# Network preferences: hostname panel

PR: https://github.com/RenkuOS/Source/pull/2561 (opened ready for review 2026-12-30), branch network-prefs-hostname, head d7368aaaf8, base 48171a5997, owner "Network preferences audit" session.

Split out of #2529 as DruSatori asked in the review there. The code is the same as in 2d8d5c3811, without the guard in the destructor, which stayed in #2529.

## Checked for duplicates (2026-12-30)

No other open PR or issue about the hostname panel; dupcheck.ps1 lists nothing. Merges cleanly with main.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, same results on both. Built from this branch alone. evidence/a-*: part I of the test program (../network-prefs-revert/evidence/svctest.cpp), first with the old add-on ("main"), then with the new one ("host").

Review: merged agent, as part of #2529, no blockers. DruSatori found no bugs in it there either.

## Open

- Known limits are in the PR. The Revert button staying active is gone once #2529 is merged as well.
