# bfs: keep later changes out of a split log entry

**High-risk change:** BFS journal.

## Summary

When a transaction is too large for the log, BFS splits it: the main part is logged, and the last sub-transaction is kept for the next log entry. The list of logged blocks was right, but their contents came from `block_cache_get()`, which returns the newest ones. For a block that both parts changed, the log entry also got the changes of the sub-transaction.

This does no harm as long as the system keeps running, because the blocks are later written in place with the right contents. After a crash or power loss before the next log entry is complete, replaying the log restores only a part of the sub-transaction.

The contents now come from `cache_next_block_in_transaction()`, which already returns those of the main part when the transaction is split. `RunArrays` keeps them in the same order as the blocks.

This is ported from R5OS, which found and fixed the problem (their issue 5862, commit f02d74ba273b). Their commit changes more than this; only the part for this problem is ported, and R5OS is the author of the commit here.

## What to know for the review

- `_WriteLogEntry()` no longer takes references to the blocks while it writes them. They belong to the open transaction, so the block cache keeps them, and their contents do not change while the journal is locked.
- The inner loop over the length of a run is gone. `_AddRun()` only accepts runs with a length of 1.
- #1855 and #2535 change the same loop. Whichever is merged later has a small conflict there; I will resolve it.
- ext2 has similar code. This does not change it.

## Revert plan

Revert the commit. The on-disk format does not change, and nothing else depends on it.

## How this was tested

Not finished yet, so this is a draft. The tests are running on x86_64 and x86_gcc2h, and I will add the results here. A normal stress run rarely splits a transaction, so the test builds have a small patch that forces it, and a counter that compares what is logged with the contents of the main part.

An earlier test build without this change, on x86_gcc2h, logged 1388 blocks of split transactions, and 391 of them had changes that belong to the next entry.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
