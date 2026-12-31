# Copyright year 2027

PR: https://github.com/RenkuOS/Source/pull/2613 (opened ready for review 2026-12-31), branch copyright-2027, head d55824e9db, base 84090b6993, owner "Network preferences audit" session.

20 files, one line each, only the year. About this system takes the year from the clock and needs no change.

## Checked for duplicates (2026-12-31)

No RenkuOS PR or issue; Haiku a1f50dbbec and AirOS still have 2026 (checked in libbe_version.rdef). R5OS not checked. #2435 and #1938 change another part of package_infos/generic/haiku; #2435 merges without a conflict, #1938 not tried.

## Results

Built on x86_64 and x86_gcc2, the new year read back: evidence/. About this system on hrev60072+4281 (built 2026-12-25), x86_64, clock at 2027-01-01: "2001-2027 The Haiku project", stock and new build. On x86_gcc2 the screenshots were black (screen saver), so the window was only looked at on x86_64.

Review: merged agent, no blockers, nothing to fix.

## Noted, not part of this

- any/makefile_engine has a "?" in its copyrights line, probably a lost copyright sign.
- Many app .rdef files end in older years (HaikuDepot 2024, Devices 2022).
