When memory runs out, the FAT driver can keep a regular file in memory without a file cache, and the kernel panics later.

`file_cache_create()` and `file_map_create()` return NULL when there is no memory. `_dosfs_read_vnode()` and `dosfs_create()` stored the result without a check. The rest of the driver takes a node without a file cache for a directory, so when the low resource manager frees such a file, `_dosfs_fsync()` calls `sync_clusters()`, which panics (`ASSERT FAILED ... v_type == VDIR`). Opening such a file panics too, with a page fault at 0x0.

The four commits:

1. **Fail when a file cache can't be created.** Opening or creating the file now fails with `B_NO_MEMORY`. `dosfs_create()` also removes the new directory entry again when a later step fails, as `dosfs_mkdir()` does. Before, it ignored the result of `publish_vnode()` and could leave the entry behind.
2. **Report why an existing file can't be opened.** `assign_inode_and_get()` turned every error into `B_ENTRY_NOT_FOUND`, so a file that couldn't be opened for lack of memory looked as if it were gone.
3. **Don't allocate memory to move an entry of the inode map.** `vcache_set_entry()` freed the entry and allocated a new one. If that failed, the entry was lost while the node was still in use. The entry is now relinked, which can't fail. The new error path in `dosfs_create()` needs this, and unlink, rename and rmdir use it too.
4. **Check for missing memory in `deget()`.** It used the result of `malloc()` without a check.

Haiku, R5OS and air/OS have the same code. No RenkuOS PR or issue covers this.

Related: #2056 is about two other low-memory bugs in the same driver. Neither PR needs the other to build, and they merge cleanly, but the low-memory runs below need both: without #2056 the driver from main stops before it gets here.

## Known limits

- The error paths for a failing `publish_vnode()`, `assign_inode()`, `pcbmap()` and the `malloc()` in `deget()` were only read, never triggered in a test.
- If removing the directory entry fails as well, an empty file stays on the disk.

## Revert plan

Four commits, all in `src/add-ons/kernel/file_systems/fat`. `git revert` of all four brings back the old behaviour, including the panics. The third can't be reverted alone, because the error path from the first one relies on it. No change to the disk format or to an interface.

## How this was tested

**Forced failures.** A test-only kernel patch makes `file_cache_create()` or `file_map_create()` fail for chosen threads.

| | main | this PR |
|---|---|---|
| 600 creates | "succeed", without a file cache | all fail with `ENOMEM`, no entry left, the same names can be created afterwards |
| unmount | fails | works |
| open after mounting again | panic, page fault at 0x0 | 400 of 400 fail with `ENOMEM`, then open with the right contents |

This was run on x86_64 and on 32-bit (x86_gcc2h). With this PR, 200 files were also moved between two directories 40 times, replaced and removed, with no wrong result, and `fsck.fat` found nothing. On x86_64 the same kind of test passed in the root directory of FAT32, FAT16 and FAT12 volumes.

**Low memory, with #2056 in the build**

- stress-ng revio, hdd and dentry with memory filled, 25 rounds each on x86_64 and 32-bit: no panic, and the volume could be unmounted. The contents of the files were not checked in these runs.
- x86_64 VM, FAT16 volume, 6 programs that create, write, read back and remove files: 1 minute with normal memory, then 2 rounds of 10 minutes with 1 MB free at the lowest point. No hang and no wrong data. All 1860 files were correct before and after mounting again, and `fsck.fat` found nothing.
- The same on a 32-bit VM with FAT32, 1 to 2 MB free at the lowest point: no hang and no wrong data, all 2234 files correct before and after mounting again, and `fsck.fat` found nothing.

**Real hardware, with #2056 in the build:** laptop (x86_64, 32 GB), 57.6 GB USB stick with FAT32. The same 6 programs ran for 5 minutes with normal memory, then 3 rounds of 10 minutes with 2 to 5 MB free at the lowest point. No panic, no hang and no wrong data, all 7077 files correct before and after mounting again, and `fsck.fat` found nothing. This run checks that nothing else broke; no file cache was seen to fail in it. The failures themselves are covered by the forced ones above.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
