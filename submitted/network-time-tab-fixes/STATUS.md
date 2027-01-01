# Time: Stop, Revert, the default server and 32-bit fractions on the Network time tab

PR: https://github.com/RenkuOS/Source/pull/2684, branch network-time-tab-fixes, head 086e47d05c, three commits on main a9d43d758f. Owner "Audit - Time Preferences". Ready for review since 2026-12-31, all CI checks passed.

## Checked for duplicates (2026-12-31)

No RenkuOS PR or issue for these. haiku/haiku has the same code. AirOS and R5OS were not compared. #2611 (draft) also changes ntp.cpp (IPv6 lookup, exit code of `Time --update`), so there may be a small conflict.

## Done

- hrev60072+4859 (built 2026-12-29) in QEMU, main and this change, same script (test/t1.sh): evidence/. Both architectures were compiled by hand on the test machines (test/build.sh), each commit too. jam builds passed in CI (x86_64, x86_gcc2h, arm64).
- More checks with this change only: test/t2.sh.
- Review: renkuos-code-reviewer, no blockers. Its findings are fixed (old error on a short answer, wording), and all tests were run again after that, except for real time servers.
- The old error text on a short answer is by reading. It was not seen on main.

## Open

- Reviews.
- Not run: arm64 (only built), riscv64.
- If the thread can't be started, nothing tells the user (as on main).
