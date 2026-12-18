bfs: remove a stale size or last_modified index entry by its value

After a crash while a file was open and growing, BFS keeps an entry under the file's old size in the `size` index for good, and the same for `last_modified`. Queries by size or modification time then find the file under a value it no longer has. If the file is deleted and its inode number is reused, they find an unrelated new file.

BFS updates these two indices only when a file is closed, from the old values it keeps in memory. A write that grows the file commits the new size to the inode at once. After a crash with the file open, the inode on disk is ahead of its index entry. The next update or removal looks for the entry under the inode's current value, does not find it ("Could not find value in index"), and the old entry stays.

Now, when the old key of these two indices is not found, BFS looks for the inode's entry by its value and removes that one. This walks the whole index, but only after such a crash, once for each file it hit.

## Found by / Standard / Other systems

- **Found by:** reading the index update path while auditing BFS after hard resets, then a crash test (below) that shows it on plain main.
- **Standard:** none for indices. Queries are a BFS feature: a query by `size` is expected to return the files that have that size.
- **Other systems:** Haiku, air/OS and R5OS have the same code, without a fallback.

## Revert plan

One commit, two files (`Index.cpp`, `Index.h`): `git revert` it. The on-disk format does not change: the fix only removes an entry that should already be gone. After a revert, such entries stay again.

## How this was tested

A crash test on the scratch disk of each VM, with BFS built with and without this change in the same tree:
1. A new BFS volume, a file of 1234 bytes, closed.
2. The file reopened, grown by 200000 bytes, synced, and kept open.
3. A hard reset of the VM.
4. After the journal replay, either the file is appended to and closed (round 1), or deleted, and a new 4-byte file created (round 2).
5. A query of `size==1234`.

| | without this change | with it |
|---|---|---|
| round 1, after the close | `size==1234` and `size==202234` both find the file | only `size==202234` finds it |
| round 2, after the delete | `size==1234` finds the new 4-byte file (same inode number) | `size==1234` finds nothing |

- x86_64 VM (BFS from main 4641666a1f, the source of the test kernel, with this commit cherry-picked): the close case 5 times (3 runs) and the delete case once, per build; results as above every time. With the change, the kernel log shows "Removing stale index entry of inode …" for `size` and `last_modified`.
- x86 gcc2 VM: 1 run of 2 rounds per build (BFS and kernel from main f975fabb3d), the same results.
- `checkfs -c` reported a clean volume after every round, with and without the change: it does not check index contents, so it cannot see these entries.
- Soak on the x86 gcc2 VM, with and without this change: 3 rounds of stress-ng file stressors (`--hdd 2 --dir 1 --rename 1 --open 1`) on one volume, each cut by a hard reset after 5 minutes, then a check that every file is found under its own size and no size query returns a file of another size, and `checkfs -c`. No index problems with either build; the new code ran once during the soak. `checkfs` exited 0 every time; its "could be freed" count grew in both builds (13730 to 41504 with the change, 25628 to 59549 without): blocks of files deleted while open are lost at a reset, which this change does not touch.
- Not run on real hardware: a hard reset of a VM reproduces the crash exactly, and the change has no hardware-dependent part.

## Known limits

- Entries left by crashes before this change are removed only when the file is next closed or deleted. Files not touched again keep them.
- Other indices are not affected: their entries are written in the same transaction as the inode.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
