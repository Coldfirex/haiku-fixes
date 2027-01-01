# Time: clock set wrong by Revert, February 29 and the minute hand

PR: https://github.com/RenkuOS/Source/pull/2667 (ready for review since 2026-12-31; all CI checks passed on the new head of 2027-01-01), branch time-prefs-clock-fixes, head d4675da1d5, three commits on main a9d43d758f. Owner "Audit - Time Preferences".

## Checked for duplicates (2026-12-31)

No RenkuOS PR or issue, open or closed. haiku/haiku and AirOS don't have these fixes; R5OS has its own Date and time page. #1244 (HiDPI) changes AnalogClock.cpp and DateTimeEdit.cpp, too, so expect conflicts.

## Done

- hrev60072+4859 (built 2026-12-29) in QEMU, main and the fix with the same script, test/fixtest.sh: evidence/x86_64.txt and evidence/x86_gcc2h.txt. Every bug shows on main and is gone with the fix.
- x86_64 was built with jam, and each commit builds. x86_gcc2h was compiled by hand on the test machine (test/b32.sh), with empty ICU headers for both versions.
- Review: renkuos-code-reviewer, no blockers. Its two corrections of the PR text are done. Not changed: the third commit message says Revert lost "up to a second or more", which can be almost two.

- 2027-01-01: DruSatori's automated review passed (comment, no approval) and asked for the public `set_real_time_clock_usecs()`. Changed in the last commit (one line, not reviewed again by the agent), answered on the PR. Retested with main and the fix, compiled by hand: x86_64 on hrev60072+4281 (test/b64.sh), x86_gcc2h on +4859; evidence/retest-*.txt, all cases right with the fix. On x86_gcc2h the first run did not count: no time zone had ever been set there, the zone step of test/fixtest.sh did nothing and the zone stayed GMT. After a zone was set by hand once, the same script set Aruba as intended (-0400 in the log); that run is the evidence. Check the "zone at start" line before using a result.
- #2671 and #2684 merge with the new head without conflicts.

## Open

- Approvals.
- Not tested: arm64, riscv64.
- By reading only: dragging the hour hand to exactly 12 may give hour 24 (older than this change, unlikely with whole pixels).
- Next, separate PRs: the Time zone tab, then network time.
