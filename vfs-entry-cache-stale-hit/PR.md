Title: vfs: ask the file system when a cached entry's node is gone
Branch: vfs-entry-cache-stale-hit (10ababbaf2 on main 76688df9fd)

When one thread opens a file while another thread unlinks it, `open()` can fail with `EBUSY` ("Device/File/Resource busy") or `B_BAD_DATA` ("Bad data") instead of opening the file or failing with `ENOENT`.

`lookup_dir_entry()` takes the node ID of a name from the entry cache, then calls `get_vnode()` for it. Nothing keeps the cache entry valid in between: the unlink can remove the name and delete the node first. Then `get_vnode()` either returns `B_BUSY` at once (the vnode is removed and busy while it is being deleted), or the file system fails to read the freed node (BFS returns `B_BAD_DATA`). `lookup_dir_entry()` returned that error as the result of the lookup.

The change: when `get_vnode()` fails for a cached entry, `lookup_dir_entry()` now asks the file system, as it does when the name is not cached. The cache is only a shortcut, so this is always correct: the file system finds the name (and takes the vnode reference itself), or reports it missing. A failed `get_vnode()` holds no reference. The cached success path is unchanged.

This also helps `O_CREAT`: `file_create_vnode()` looks the name up first, and a stale entry made the create fail with `B_BUSY`; now the file system reports the name missing and the file is created.

## Found by / Standard / Other systems

- **Found by:** a reproducer written while testing #1737 (`cerace.c`: 4 threads create with `O_CREAT | O_EXCL` and unlink 4 names, 2 threads open them). Logging on a test kernel showed every `EBUSY` and `B_BAD_DATA` came from an entry cache hit in `lookup_dir_entry()`.
- **Standard:** POSIX `open()`: the name exists and is opened, or it doesn't and `open()` fails with `ENOENT`. `EBUSY` is for devices and mount points, and "bad data" is never a valid result.
- **Other systems:** Haiku has the same code. FreeBSD's name cache treats a failed `vget()` of a vnode that is being destroyed as a cache miss, and `namei()` then calls the file system's lookup.
- **Not a BFS fix:** taking the name out of the entry cache before the node is removed in `bfs_unlink()` (tried first) changed nothing: the window is between the cache lookup and `get_vnode()` in the VFS, with no lock that BFS could take.

## Revert plan

Revert the commit (independent of other PRs; nothing on disk changes). `open()` of a name being unlinked can then fail with `EBUSY` or `B_BAD_DATA` again.

## How this was tested

On main 76688df9fd with #1511, #1532, #1657 and #1737 in both builds (so that the soak doesn't stop on the bugs they fix, and #1737's errors don't mix in), so only this change differs; kernel and bfs built and installed for each build, and checked by md5 at the loaded paths. `cerace.c`, 60 s per round, fresh volume, `checkfs` after each round:

| per round | without | with this change |
|---|---|---|
| `open()` fails with `EBUSY`, x86_64 | 118, 132, 120 | 0, 0, 0 |
| `open()` fails with `B_BAD_DATA`, x86_64 | 11, 9, 3 | 0, 0, 0 |
| `open()` fails with "General system error", x86_64 | 0, 3, 2 | 0, 0, 0 |
| same three, x86 gcc2 | PENDING | PENDING |
| `checkfs` | clean | clean |

- About 20 million operations per round on x86_64 with and without the change (19.6-19.9 million with it, 20.1-21.9 million without).
- stress-ng soak with the change (filerace, dir, rename, xattr, dentry, metamix, 2 runs of 1 minute each): x86_64 all completed, `checkfs` clean after each run; x86 gcc2 PENDING.
- Builds without warnings in `src/system/kernel/fs`: PENDING (count both arches in the next runs).

🤖 Generated with [Claude Code](https://claude.com/claude-code)
