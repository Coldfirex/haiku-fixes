Title: NetAddressTest: check BNetAddress's R5 size on 32-bit only
Branch: netapi-addresstest-size

NetAddressTest required `sizeof(BNetAddress)` to be 52, the BeOS R5 size. That holds only on 32-bit, where R5 binary compatibility applies. On x86_64 the class has 8-byte pointers and is larger, so the test failed at its first check and tested nothing. The check now only runs on 32-bit. Test change only.

Haiku master has the same test.

## Revert plan

Revert c27288a. Nothing depends on it.

## How this was tested

The test built from main and from this branch, run against the same libbnetapi.so:

| Build | main | this change |
|---|---|---|
| x86_64 | "expected sizeof(netAddr) to be 52 - is 56" | "Everything went fine." |
| x86_gcc2 (gcc 2.95.3) | "Everything went fine." | "Everything went fine." (size still checked) |
| x86 secondary (gcc 15) | "Everything went fine." | "Everything went fine." (size still checked) |

## Known limits

- None known.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
