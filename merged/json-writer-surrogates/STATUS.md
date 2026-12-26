# BJsonTextWriter: characters above U+FFFF as surrogate pairs
PR #2228, branch json-writer-surrogates = ce3f430891. Owner pr-watch. READY since 2026-12-26.
Tests: base 4e920a21cf without / with, UnitTester JSON suites on x86_64 and x86_gcc2h (VM 110, hrev60072+3596): old fails TestString, new passes. Small program with gcc 15.3 and 2.95 on 32-bit: old never ends / wrong text, new passes. evidence/.
Reviews: completeness, REVIEW.md, ponytail audit, renkuos-code-reviewer, /code-review: nothing left to fix. HaikuDepot passwords with such characters: named in the PR.
Duplicates: none (open and merged PRs, haiku/haiku, R5OS, air/OS); #2029 is the parser side.
DruSatori approved ce3f430891 on 2026-12-26 (doesn't count for branch protection).
MERGED 2026-12-26 19:34Z.
