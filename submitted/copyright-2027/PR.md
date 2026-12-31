## Summary

Changes the last copyright year from 2026 to 2027 in the texts that name it. 20 files, one line each, only the year:

- the boot loader menu ("Copyright 2004-2026 Haiku, Inc.")
- the version information of libbe and DriveSetup
- 17 package descriptions, such as haiku, haiku_devel, haiku_loader and webpositive

About this system needs no change: its Haiku line takes the year from the clock, and the RenkuOS line says "2026-present".

## Revert plan

Revert commit d55824e9db. Nothing depends on it, only texts change.

## How this was tested

- **Build:** DriveSetup, AboutSystem, haiku_loader.hpkg and libbe.so were built on x86_64 and x86_gcc2. The new year was read back from DriveSetup, libbe.so, the boot loader's menu code and the haiku_loader package on both.
- **About this system:** opened with the clock set to 2027-01-01 on hrev60072+4281 (built 2026-12-25), x86_64 in QEMU. It shows "2001-2027 The Haiku project", both the installed version and the one built from this branch.

## Known limits

- The boot loader menu was not looked at on screen, and of the 17 packages only haiku_loader was built.
- Copyright comments in source files, copyrights of other companies, and apps whose version information already ended before 2026 are left as they are.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
