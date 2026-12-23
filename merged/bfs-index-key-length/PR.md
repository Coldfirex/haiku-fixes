<!-- POSTED 2026-12-19 as #1732, branch bfs-index-key-length 14e73d00ee. -->
Title: bfs: let attributes that are too short for their index be removed

Since #715, an index of a fixed-size type (int32, int64, float, double) doesn't take keys that are shorter than its type: `BPlusTree::Insert()` and `Remove()` return `B_BAD_VALUE` for them. `Index::Update()` and checkfs relied on that error to leave such values out of the index.

Removing such an attribute didn't work, though. If a file has, say, a 2-byte string attribute named like an int32 index, `rmattr` fails with "Invalid Argument" and the attribute stays. With no new key, `Index::Update()` passed `Remove()`'s `B_BAD_VALUE` on, and `Inode::RemoveAttribute()` gave up. This happens for attributes kept in the inode (small data); for attributes in their own file, the result was already ignored.

This makes the tree's check public as `IsValidKeyLength()` and checks the length before calling `Remove()` and `Insert()`, instead of interpreting their error, as KevinAdams05 and dcbeckman suggested in the review of #994. A key that is too short is then never indexed, in all three places (index update, removal, checkfs), and `B_BAD_VALUE` from the tree is a real error again. Nothing else changes: a short new value still doesn't make the write fail.

Haiku doesn't have the length check (short keys go into the tree there), so it isn't affected.

This touches the same lines of `Index::Update()` as my #1614. The two don't depend on each other; whichever is merged second, I'll rebase it.

## Revert plan

Revert the commit. Nothing depends on it; such attributes then can't be removed again.

## How this was tested

A fresh BFS volume (2048-byte blocks) with an int32, int64, float and double index. For each index, a file gets a 1-byte string attribute of that name, which is then overwritten with a real value of the index type (it must be found by a query), overwritten with a short value again (the old value must be gone from the index), and removed. Once on an empty file, once on a file with 30 other attributes of 100 bytes (the short value still fits into that inode, so both cases are small data). The volume is remounted and the attributes left behind are removed. Then a soak: random files get short values, real values, or lose the attribute, and after every step a query must find exactly the real values, each once. Ten of the soak files have so many attributes that theirs go into attribute files; without the change, failures only showed on the others, as expected. Then `checkfs -c`. BFS from main 76688df9fd with and without the commit (BFS is unchanged between that and the current main), md5 of the loaded file checked after each restart.

| | Without the change | With the change |
|---|---|---|
| x86_64 laptop (real hardware, USB disk, nightly hrev60072+3092) | all 8 short attributes can't be removed ("Invalid Argument"), also after remount; the soak stops at 20 failed removals | all 8 added, overwritten both ways and removed, also after remount; soak 13,851 steps in 10 minutes, 0 failures |
| x86 gcc2 (VM, nightly hrev60072+2732, BFS built there) | the same: all 8 can't be removed, also after remount; the soak stops at 20 failed removals | all 8 added, overwritten both ways and removed, also after remount; soak 14,536 steps in 10 minutes, 0 failures |

- `checkfs -c` after every run, with and without the change: no blocks lost or used twice (210 attribute files on the volume).
- Without the change, the same on the installed nightly's own BFS.
- Longer soak, x86_64 (VM, nightly hrev60072+2732, kernel and BFS from main 76688df9fd with the change): the 8 cases pass, then 1 hour of the soak, 77,890 steps, 0 failures; `checkfs -c` clean (264 nodes, 210 attribute files, 14 attribute directories); no panics.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
