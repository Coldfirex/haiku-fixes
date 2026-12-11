Title: libnetapi: advance the cookie in GetNextPersistentNetwork()
Branch: netapi-persistent-network-cookie

`BNetworkRoster::GetNextPersistentNetwork()` never advanced `*cookie`, so every call returned the first saved network and the usual `while (GetNextPersistentNetwork(&cookie, network) == B_OK)` loop never ended. net_server answers with the network at the given index, and `B_BAD_INDEX` past the last one, so advancing the cookie is all that is needed. `GetNextInterface()` in the same file already does it.

The function now also returns `B_BAD_VALUE` for a NULL cookie, as `GetNextInterface()` does, instead of crashing, and an unused local is gone.

Nothing in the tree calls it, so no caller depends on the old behaviour. Haiku master has the same code.

## Revert plan

Revert c13168f. Nothing depends on it.

## How this was tested

A test program (`nl2.cpp`, in the hf record) against libbnetapi.so built from main and from this branch, the same way for both, chosen with LIBRARY_PATH; nothing was installed. It ran under the guarded heap (`MALLOC_DEBUG=g`). It saved two test networks through net_server, walked them, and removed them again; the saved-network settings were compared before and after.

| Case | main | this change |
|---|---|---|
| Two saved networks, 6 calls | "nl2-test-a" 6 times, cookie stays 0 | "nl2-test-a", "nl2-test-b", then `B_BAD_INDEX` |
| NULL cookie | crash (SIGSEGV; on x86_gcc2 the team stops in debug_server) | `B_BAD_VALUE` |

The results are the same on x86_64 (gcc 15) and on x86_gcc2, with both gcc 2.95.3 and the x86 secondary architecture (gcc 15). Exported symbols are unchanged.

## Known limits

- The cookie is an index into net_server's list, so adding or removing a saved network during a walk can skip or repeat one. That is how `GetNextInterface()` behaves as well.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
