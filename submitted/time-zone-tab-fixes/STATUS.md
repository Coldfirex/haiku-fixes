# Time: selection, hidden times and Revert on the Time zone tab

PR: https://github.com/RenkuOS/Source/pull/2671, branch time-zone-tab-fixes, head 85d8bb5734, three commits on main a9d43d758f. Owner "Audit - Time Preferences". Ready for review since 2026-12-31, all CI checks passed.

**Merge #2667 first** (different files). Without it, Revert after a zone change with the hardware clock on local time leaves the clock off by the zone offset. main has that bug too, but there the button stays disabled.

## Checked for duplicates (2026-12-31)

No RenkuOS PR or issue. haiku/haiku and AirOS have the same code without a fix. #1244 (HiDPI, draft) also changes ZoneView.cpp.

## Done

- hrev60072+4859 (built 2026-12-29) in QEMU: main, this change, and this change with #2667 ("combo"), same scripts: evidence/. Every bug shows on main and is gone with the fix, except that on x86_gcc2h the selection was only seen to jump back later, not at once.
- x86_64 was built with jam, and each commit builds. x86_gcc2h was compiled by hand on the test machine (test/b32z.sh).
- The Revert button is still enabled after Revert in 12 of 12 tries on main and with this change alone, 0 of 12 with #2667 (test/revloop.sh).
- Revert from another tab: right on both (test/tabrev.sh).
- Review: renkuos-code-reviewer, no blockers. Needless braces removed after the tests, x86_gcc2h object file identical.

## Mistake to avoid

The first x86_64 "fix" and "combo" binaries didn't have the third commit: jam kept an old object file. Found because their results differed from x86_gcc2h. Delete the objects before each build and check a new symbol with nm.

## Open

- Reviews.
- Not tested: arm64, riscv64.
- By reading only, older than this change: the zone tab doesn't get B_LOCALE_CHANGED, so a new time format may need a restart of Time. A current zone that is not in the list is named in the default language of ICU.
- Next, separate PR: network time.
