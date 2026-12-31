# Time: clock set wrong by Revert, February 29 and the minute hand

PR: https://github.com/RenkuOS/Source/pull/2667 (draft since 2026-12-31, ready once CI has passed), branch time-prefs-clock-fixes, head d349254a5b, three commits on main a9d43d758f. Owner "Audit - Time Preferences".

## Checked for duplicates (2026-12-31)

No RenkuOS PR or issue, open or closed. haiku/haiku and AirOS don't have these fixes; R5OS has its own Date and time page. #1244 (HiDPI) changes AnalogClock.cpp and DateTimeEdit.cpp, too, so expect conflicts.

## Done

- hrev60072+4859 (built 2026-12-29) in QEMU, main and the fix with the same script, test/fixtest.sh: evidence/x86_64.txt and evidence/x86_gcc2h.txt. Every bug shows on main and is gone with the fix.
- x86_64 was built with jam, and each commit builds. x86_gcc2h was compiled by hand on the test machine (test/b32.sh), with empty ICU headers for both versions.
- Review: renkuos-code-reviewer, no blockers. Its two corrections of the PR text are done. Not changed: `_kern_set_real_time_clock()` could be the public `set_real_time_clock_usecs()`, and the third commit message says Revert lost "up to a second or more", which can be almost two.

## Open

- CI, then mark it ready.
- Not tested: arm64, riscv64.
- By reading only: dragging the hour hand to exactly 12 may give hour 24 (older than this change, unlikely with whole pixels).
- Next, separate PRs: the Time zone tab, then network time.
