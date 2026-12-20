Title: bfs: don't cache the ID of a file that wasn't created
Branch: bfs-create-entry-cache (1c15c0f0e3 on main 76688df9fd)

When several threads create the same file at the same time, the ones that lose can make other threads' `open()` of that name fail with "General system error", and BFS logs lines like

    bfs: inode at -2125984568 requested!

`bfs_create()` added the name to the entry cache before it knew whether `Inode::Create()` had worked, and removed it again if it hadn't. When the creation failed, the ID it added was never set: it is the uninitialized variable of the VFS caller, in practice a kernel stack address (-2125984568 is 0xffffffff81487ec8). A thread that looked up the same name in between got that value from the cache, and `bfs_get_vnode()` refused it. The VFS always asks `create()` for `O_EXCL`, so this happens every time two threads race to create the same name.

The change:

- `bfs_create()` adds the name to the entry cache only when the file was created. The failure path still removes the name, as before.
- A second, small fix found while checking the other `entry_cache_add()` calls in BFS: when `bfs_remove_dir()` can't end its transaction, it put the directory's `..` entry back with the directory itself as the parent (`id` instead of `directory->ID()`), so `..` in it led back to itself until the entry left the cache. This one needs a failed commit and wasn't reproduced; it is a separate commit.

## Found by / Standard / Other systems

- **Found by:** stress-ng `--filerace`, which logged "inode at N requested!" with N negative. A stack trace of the request (`_user_open` -> `file_create` -> `lookup_dir_entry` -> `get_vnode` -> `bfs_get_vnode`) showed it was an entry cache hit.
- **Standard:** POSIX `open()`: an existing file is opened, a missing one fails with `ENOENT`, and `O_CREAT | O_EXCL` on an existing name fails with `EEXIST`. A general error for a name that another thread is creating isn't among them.
- **Other systems:** Haiku has the same code (both spots). Linux attaches an inode to its dentry (`d_instantiate()`) only after the file system has created it.

## Revert plan

Revert the two commits (independent of each other and of other PRs; nothing on disk changes). Racing creates then make `open()` fail with B_ERROR again.

## How this was tested

On main 76688df9fd, x86_64 (VM on SSD) and x86 gcc2 (VM on a spinning disk), with #1511, #1532 and #1657 in both builds (so that the soak doesn't stop on the bugs they fix), so only this change differs. A small reproducer, `cerace.c` (4 threads create with `O_CREAT | O_EXCL` and unlink 4 names, 2 threads open them), 60 s per round, fresh volume, `checkfs` after each round:

| per round | without | with this change |
|---|---|---|
| `open()` fails with "General system error", x86_64 | 138, 177, 157 | 0, 2, 1 |
| same, x86 gcc2 | 193, 164, 209 | 7, 6, 4 |
| "inode at N requested!", x86_64 | 11, 0, 0 | 0, 0, 0 |
| same, x86 gcc2 | 0, 0, 10 | 0, 0, 0 |
| `checkfs` | clean | clean |

- In 8 more rounds with the change on x86_64: no "inode at N requested!" at all, and 0 to 3 of these errors per round. So with the change 0 to 7 remain per round (about 20 million operations), against 138 to 209 without. These leftover ones don't come from this bug: they come with no bad ID, and when the kernel's B_ERROR returns on the open path were logged (x86_64), none of them fired. Their cause is still open.
- stress-ng soak with the change (filerace, dir, rename, xattr, dentry, metamix, 2 runs of 1 minute each), on both: all completed, `checkfs` clean after each run.
- Builds without warnings in `src/add-ons/kernel/file_systems/bfs` on both.

## Known limits

- `open()` of a name that another thread is unlinking can still fail with `EBUSY` or `B_BAD_DATA` (about 100 per round in the test above, with and without this change): the entry cache still has the name of a file that is being deleted. That is a separate problem in how removed vnodes are looked up, not touched here.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
