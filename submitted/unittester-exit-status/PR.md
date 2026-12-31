## Summary

`UnitTester` always exits with 0, also when tests fail, so a script or a CI job can't use its result. It also mishandles a test add-on that fails to load.

- **Exit status:** `BTestShell::Run()` now returns 1 if a test failed, if an unknown test was asked for, or if there are no tests. `--help` and `--list` still return 0.
- **Add-ons that fail to load:** `LoadSuitesFrom()` went on after `load_add_on()` had failed, and called whatever the function pointer held. That was `getTestSuite()` of the previous add-on, or garbage if there was none. Now it prints the error and skips the add-on. If all tests were to run, the exit status is 1. With tests selected by name, such an add-on doesn't matter unless the test is missing.

## Revert plan

Revert commit 19f1505278. Nothing else depends on it.

## How this was tested

`UnitTester` and `libcppunit.so` built from `main` without and with this change, on hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h, with small test add-ons made for this. The exit status was the same on both architectures:

| Case | Before | With this change |
|---|---|---|
| All tests pass, or a passing test selected by name | 0 | 0 |
| `--list`, `--help` | 0 | 0 |
| A test fails | 0 | 1 |
| Unknown test name | 0 | 1 |
| No tests installed | 0 | 1 |
| Broken add-on, loaded after a good one | 0, reported as "OK" | 1, with the load error |
| Broken add-on, loaded first | crash | 1, with the load error, and the other tests run |
| Broken add-on, passing test of another add-on selected by name | 0, broken add-on reported as "OK" | 0, with the load error |

With real test suites, on x86_64:

- **Shared Kit suite:** 3 of its tests fail on `main`. The exit status was 0 before, and is 1 now.
- **Support Kit suite without its helper library:** it can't be loaded. `UnitTester --list` crashed before, and now prints "Missing library" and lists the other tests.

## Known limits

- A test that crashes or calls `debugger()` still ends the whole run, as before. The Support Kit suite does this on `main`, with and without this change.
- Any library in the `lib` folder of the tests that can't be loaded now makes a run of all tests fail, not only the test add-ons.
- Not tested: the real suites on x86_gcc2h, as the Support Kit and Shared Kit ones don't compile there on `main`, arm64, and riscv64.
- #2203 changes the same function. Both merge without conflicts.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
