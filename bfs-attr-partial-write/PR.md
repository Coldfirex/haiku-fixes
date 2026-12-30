Draft. Still to do: the test on real hardware.

## What

A program that writes an attribute in pieces can lose data on BFS. `fs_write_attr()` at position 0 replaces the attribute, and at any other position it changes a part of it. The rest has to stay, and in these cases it didn't:

| Example | Before | With this change |
|---|---|---|
| Write 10 bytes at position 100 of an attribute of 8192 bytes | the attribute has only 10 bytes left | 8192 bytes, 10 of them changed |
| Write 100 bytes, then the other 8092 at position 100 | the first 100 bytes are zero | all 8192 bytes are there |
| Write 10 bytes at position 20 of an attribute of 100 bytes | the attribute ends after 30 bytes | 100 bytes, 10 of them changed |
| Create an attribute with a write of 10 bytes at position 30 | it has 10 bytes instead of 40, and they are zero | 40 bytes, the first 30 are zero |

No error is returned in any of them.

## Why

BFS keeps small attributes in the inode of their file, and larger ones in a file of their own. `Inode::WriteAttribute()` moves an attribute between the two when its size changes, and `_AddSmallData()` writes the ones in the inode. Neither looked at what the write leaves alone:

* If the end of the write fit into the inode, the attribute was moved back there with only the new part, and its file was removed. Now only a write at position 0 does that, as it replaces the attribute.
* If the new part didn't fit into the inode anymore, the old attribute was removed from there and only the new part went into the new file. Now the old data is written to the file first, and the attribute is only removed from the inode if that worked.
* In the inode, the attribute's size was set to the end of the write. Now it can only grow, unless the write is at position 0.
* A new attribute got the size of the data without the position, so its data was behind its end.

Two small things in the same function: an attribute that only moves to its own file is now reported to node monitors as changed instead of created, and the old data for the index is only read when the index is updated, which is for writes at position 0.

air/OS found and fixed the same problems in [73e2afbcce](https://github.com/airos-works/haiku/commit/73e2afbcce); the fixes are taken from there. Haiku has the same code.

#2458 fixes a kernel panic in the same function (`rw_lock_read_unlock(): lock ... not read-locked`). The two changes don't depend on each other and can be merged in any order, but the new test can run into that panic, or into a hang with the same cause, on a kernel without #2458, for example in its case "a gap that moves the attribute".

## Not changed

A write at position 0 through `fs_open_attr()` without `O_TRUNC` still replaces the attribute if the new data fits into the inode, whatever its size was.

`O_TRUNC` still doesn't remove the data of an attribute in the inode. A write at position 0 replaces it anyway. If the first write is at another position, the old data around it now stays completely; before, it was cut off at the end of the write. The comment there says so now.

## Revert plan

Revert the commit. It changes no on-disk format, setting or public API, so there is nothing to clean up. After a revert, attributes written in pieces can lose data again; those written meanwhile stay as they are.

## How this was tested

`bfs_attr_partial_write_test` is new. It writes attributes in pieces and compares all of them with a copy in memory after each change. It is most of the added lines, which is why this is over 400.

All builds below are hrev60072+4281 with #2458, without and with this change. "Four programs" run the random test at the same time, each on its own files. "Full volume" fills a 96 MiB volume with large attributes, checks them and removes half, 20 times. In the low memory runs another program takes nearly all memory and swap. In the stress run, 6 programs write, check and remove attributes for 400 s with normal and 400 s with low memory.

| | Without | With, x86_64 (VM) | With, x86_gcc2h (VM) |
|---|---|---|---|
| Fixed cases | 9 of 11 fail | all pass | all pass |
| Random changes | 100 of 100 rounds fail | 600 rounds, 24000 changes, no failure | the same |
| Four programs | all fail | no failure | no failure |
| Full volume | 1041 bad of 1217 files | 0 bad of 1212 | 0 bad of 1212 |
| Four programs, low memory (lowest: 2 MB free) | not run | 317 runs, 0 bad | 222 runs, 0 bad |
| Stress, normal memory | not run | 26001 files, 0 bad | 22691 files, 0 bad |
| Stress, low memory (lowest: 0 MB free) | not run | 2396 files, 0 bad | 11843 files, 0 bad |
| `checkfs -c` after each part | no errors | no errors | no errors |

The results without the change are the same on both. There were no panics in these runs. With this change but without #2458, the new test ran into the panic described above on x86_64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
