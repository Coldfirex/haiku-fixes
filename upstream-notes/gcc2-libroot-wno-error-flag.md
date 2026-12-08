# Open: x86_gcc2 libroot C files get -Wno-error=incompatible-pointer-types (found 2026-12-08)

VM 109 (x86_gcc2 tree gatesrc, BuildConfig HAIKU_CC_IS_LEGACY_GCC_x86_gcc2 = 1), RenkuOS main 398eb8004, no patches:
`jam libroot.so` after a checkout fails: every recompiled libroot C file (arch/x86/fenv.c, unistd/brk.c, truncate.c,
ttyname.c, musl/math/x86, glibc/arch/x86, printf_fphex.c) is compiled by gcc2 with -Wno-error=incompatible-pointer-types
-> "cc1: Invalid option". The flag is added in posix/time, glibc/libio and glibc/regex Jamfiles only for non-legacy
compilers (b84f32f55, 2026-10-13, already in the 2026-12-07 base, when fenv.c and brk.c compiled fine in the same tree).
So it leaks from those SubDirs (SubDirCcFlags inside "on $(architectureObject)"?) - cause not found yet. Not caused by the
stress-ng batch (same failure on stock main). Check whether a clean gcc2 build / CI shows it before reporting.
