## Summary

Renaming a file over another one on an NTFS volume panics the kernel: "ntfs_inode_close: N already in cache!". Saving a file by replacing the old one does exactly that.

`ntfs_fuse_rm()` opened the file and its parent directory, and then asked the VFS for the file's vnode. If that wasn't in memory, loading it opened both of them a second time, which the NTFS library doesn't allow. A rename over a file that isn't open always got there, and so did removing a file or an empty folder that hadn't been looked up since mounting.

- The vnode is now fetched before anything is opened.
- A vnode that is just being evicted or loaded stays busy as long as we hold the volume lock, because that needs the lock, too. `get_vnode()` gives up after 10 seconds, and then the file was removed without telling the VFS. Now the lock is released until the vnode is gone or loaded, and the operation is tried again.
- An open file that is removed or replaced gets a hidden name (`.ghost-ntfs-3g-...`) until it is closed. That name could stay on the disk after closing; now it is removed. A new hidden name no longer deletes a file that already has that name.
- A rename that fails returns the first error, and not whatever cleaning up left in `errno`.
- A rename now gets the vnode of the renamed file before it changes anything, and waits for it, and for the parent directories, in the same way. Before, a rename could be done on the disk and still return "busy".
- Renaming a file to another hard link of itself now does nothing and succeeds, as POSIX asks. The same goes for its own short (8.3) name. Before, one of the names was removed.
- Removing or replacing a file by its short name also removes its long name, and the other way around. Both are now forgotten, and Tracker and other programs watching the folder are told the long name. Before, the other name could still be found after the file was gone.
- A removal that fails is no longer reported as done, unless the hidden name was already made. That case is as before.

#900 fixed the same panic for removing folders. Haiku has the same code.

## Things to know

- If the vnode is being evicted or loaded, removing, replacing or renaming the file still holds the volume lock for about 10 seconds, as before, until `get_vnode()` gives up. After that it waits without the lock, at most 10 minutes for each retry. There are two retries for removing, and four for renaming, since the file, the one it replaces, and the parent directories can all be busy.
- Hidden files left behind by a crash now stay until someone removes them. Before, one of them could be deleted when a new hidden name happened to have the same number.
- #2272 changes `fs_rename()` as well. Whichever of the two is merged second needs a small adjustment, which I'll make. The first version of this PR was also tested together with it.

## Revert plan

Revert the commit. It touches only the ntfs driver, and changes nothing on the disk format. Renaming over a file then panics again.

## How this was tested

On an x86_64 and an x86_gcc2h VM, with an NTFS volume in an image file and this [test script](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/test.sh). A [test-only change](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/test-only.diff) delays evicting or loading a chosen vnode, makes hard links and short names, and lets a removal fail, so that these cases are always met.

**This version (9c4b4c5fd9), without #2272**

| | x86_64 | x86_gcc2h |
|---|---|---|
| Whole script | [103 of 103 checks passed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/v2-x86_64-with-fix.txt) | [103 of 103 checks passed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/v2-x86_gcc2h-with-fix.txt) |
| Only the part about short names and failed removals, on an earlier, unpushed version without the change for it | [4 of 38 failed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/v2-x86_64-names-before.txt) | [4 of 38 failed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/v2-x86_gcc2h-names-before.txt) |
| Stress: threads write, replace, move, remove, read, and list the same files | [29 of 29 checks passed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/v2-x86_64-stress-with-fix.txt), with only 0 to 3 MB free at the lowest in the low-memory rounds | [29 of 29 checks passed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/v2-x86_gcc2h-stress-with-fix.txt), but memory was never short (2.3 GB free) |

There was no panic. Removing a file whose vnode is being evicted or loaded took 10 s, or 60 s when evicting it takes 60 s.

**The first version of this PR (b5f76c6eb2), compared with main.** Both kernels also contained the first two commits of #2272.

| x86_64 | Without this change | With b5f76c6eb2 |
|---|---|---|
| Rename over a file that was just written | panic | works |
| Rename over a file that isn't in memory | panic | works |
| Remove a file that isn't in memory | panic | works, for an empty folder as well |
| Replace a file that is open (3 cases) | works, but the hidden file stays on the disk | works, nothing is left after closing |
| Remove a file while its vnode is being evicted | reported as removed, but another file in the folder was gone as well | works |
| Remove a file whose vnode takes 60 s to evict, or is being loaded | works, without telling the VFS | works |
| Whole script at that time | [3 panics](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_64-without-fix-panics.txt), and [10 failed checks](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_64-without-fix.txt) in the parts that could run | [39 of 39 checks passed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_64-with-fix.txt) |

On x86_gcc2h: [3 panics](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_gcc2h-without-fix-panics.txt) and [9 failed checks](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_gcc2h-without-fix.txt) without the change, [39 of 39](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_gcc2h-with-fix.txt) with it. I haven't looked into how the other file got lost without the change.

**Stress with b5f76c6eb2 and #2272**

- x86_64 VM: main panicked in the first round. With both changes, 14 rounds with 0 to 3 MB free: [60 checks passed, 1 failed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_64-low-memory-stress-with-fix.txt). One file could not be opened for reading: "busy" after 11 s. That is in the lookup, which this change doesn't touch and which waits the same way on main.
- Real hardware: Dell XPS 15 9560 (8 CPUs, 32 GB, BFS on NVMe, x86_64), with other fixes of mine as well ([build](https://github.com/Coldfirex/haiku-fixes/blob/main/fs-null-file-cache/evidence/laptop-2026-12-29-build.txt)). 10 rounds, 6 of them with only 1 to 4 MB free: [41 checks passed, 0 failed](https://github.com/Coldfirex/haiku-fixes/blob/main/ntfs-rename-existing/evidence/x86_64-laptop-stress-with-fix.txt), no panic. The current version has not been run on real hardware.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

