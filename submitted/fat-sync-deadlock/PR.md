fat: sync file data without holding the FAT or the vcache lock

`sync` on a FAT volume can hang the volume for good while a file on it is being written. Every later call on the volume (`df`, `open`, another `sync`) waits too, until the machine is reset.

`dosfs_sync()` held the volume mutex and `pm_fatlock` (as writer) while `sync_all_files()` wrote the data of every file:

- `sync` writes a file's pages and needs that file's map (`FileMap::Translate()`), and waits for the map's mutex;
- the page writer holds that mutex while it asks `dosfs_get_file_map()` for the clusters, which waits for `pm_fatlock`, held by `sync`.

Now `dosfs_sync()` writes the file data first, without both locks, and then the FAT, the directories and the fsinfo sector with them, as before. The other places that change a file's cache already drop `pm_fatlock` first.

`sync_all_files()` also got and put every node while holding the vcache lock as reader. Without `pm_fatlock`, a file can now be removed meanwhile, and the `put_vnode()` of `sync` then frees it: `dosfs_remove_vnode()` asks for the vcache lock again, which does not return while a writer waits for it. The first version of this change hung exactly so on the 32-bit VM. Now it notes the node IDs under the lock and syncs the nodes after dropping it.

## Found by / Standard / Other systems

- **Found by:** a stress test of other page writer changes with the scratch disk formatted FAT (`stress-ng --revio 2` and file copies with `sync` in a loop). The kernel debugger showed `sync` waiting for a file map mutex held by the page writer, and the page writer waiting for `fatlock`, held by `sync`.
- **Standard:** POSIX `sync()` schedules the writes and returns; nothing allows it to block the file system for good.
- **Other systems:** Haiku, air/OS and R5OS have the same lock order in `dosfs_sync()`. FreeBSD's `msdosfs_sync()`, where this driver comes from, calls `VOP_FSYNC()` for each vnode with only that vnode locked, and syncs the device (the FAT) after that.

## Revert plan

One commit, two files of the FAT driver (`kernel_interface.cpp`, `vcache.cpp`): `git revert` it. Nothing depends on it. After a revert, `sync` on FAT can hang again under write load.

## How this was tested

A test that hung plain main in both of its runs: a FAT scratch volume, `stress-ng --revio 2` on it for 10 minutes, copies of a 16 MiB file, and `sync` every 2 s; a `sync` that does not return within 120 s counts as a hang. The FAT driver was built from this branch and from main f975fabb3d in the same tree and loaded as a non-packaged add-on (checked after each mount), with the stock kernel.

| | main f975fabb3d | with this change |
|---|---|---|
| x86_64 VM | hung before the first `sync` returned | 3 of 3 rounds, 67-76 syncs each |
| x86 gcc2 VM | hung the same way | 3 of 3 rounds, 59-65 syncs each |

In every round with the change, the copied files were intact and the volume unmounted. The stacks of the hangs on main are the deadlock described above.

Not run on real hardware: the change is only the lock order inside the FAT driver, with nothing that depends on the disk, and the hang reproduced the same way on both VMs. (A try on a laptop's 2 TB USB disk did not count: FAT mounted it read-only.)

## Known limits

- `sync_all_files()` now allocates a list of the volume's node IDs; if that fails, `sync` returns `B_NO_MEMORY` without writing the file data.
- stress-ng counted `ftruncate()` failing with EINTR at the end of some rounds, when its own timeout signal arrives. The unchanged driver does the same, and POSIX allows it.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
