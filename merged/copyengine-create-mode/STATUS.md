# BCopyEngine: create files only readable by their owner
PR #2229, branch copyengine-create-mode = 3873a88f00 (message only changed since the tests on b2e812fc98). Owner pr-watch.
Tests: CopyEngineModeTest without / with, x86_64 and x86_gcc2h (both compilers), VM 110, hrev60072+3596: old fails, new passes. A variant that returns before setting the permissions when an attribute fails also fails the test. evidence/. Not tested: data that can't be copied, a package update with the new libbe installed.
Reviews: a first version removed the file when an attribute failed, which could lose a complete file in a package rollback; now only a failed data copy removes it. Last check: nothing left to fix.
#2096 (idumych, open) changes the same function: whichever is merged second needs a small rebase; keep our create mode.
DruSatori approved b2e812fc98 on 2026-12-26 (doesn't count for branch protection). Partial files: nothing on main relies on them (#1824 moves partial downloads).
MERGED 2026-12-26 19:34Z.
