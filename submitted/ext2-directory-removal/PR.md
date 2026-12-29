On ext2, ext3 and ext4 volumes, `rmdir()` removes directories that still have files in them, and the files are gone. `rename()` over an existing directory does the same. This also fixes several other ways to lose files or damage a volume while directories are removed, replaced or moved.

## What is wrong

- `ext2_remove_dir()` and `ext2_rename()` never check whether a directory is empty. `unlink()` also accepts directories, and `rmdir()` accepts files. `rmdir()` on a file can even free the directory that the file is in, with everything else in it.
- When `rename()` replaces a directory, the link count of its parent is not reduced. When that parent is removed later, its inode is not freed, and new files could still be created in it and were lost.
- `rename()` can move a file into a directory that was already removed.
- `ext2_rename()` ignores errors, for example when the existing entry is a mount point, and commits the rename anyway.
- After a failed `unlink()`, `rmdir()` or `rename()`, the file stays marked as removed, although it is still there. Data that was not written yet is dropped.
- `..` stays in the entry cache with the old parent after a directory is moved, or when a new directory gets the inode number of a removed one. `b/x/..` then leads to the wrong directory.

## What changes

There is one commit for each problem, with the details in its message. A full directory is now refused with `B_DIRECTORY_NOT_EMPTY`, `unlink()` on a directory with `B_IS_A_DIRECTORY` (`remove()` in libroot needs this to call `rmdir()`), and `rmdir()` on a file with `B_NOT_A_DIRECTORY`, as BFS does. POSIX asks for the same in `rmdir()` and `rename()`.

The commits build on each other, so they are in one pull request.

There is one additional lookup in the directory for each `rmdir()` and each `rename()` over a directory. Its cost was not measured.

Haiku, air/OS and R5OS have the same code.

## Revert plan

Revert the merge. The format on disk does not change. Volumes that were damaged before are not repaired by this change; `e2fsck` can do that.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested on file system images, in VMs and on a laptop.

Both builds are hrev60072+4281 with the ext2 add-on and kernel of `main` at 7be645aa65 plus #2375, so that changes made after a `sync` are not lost, which is a separate bug. "Fixed" also has this change. Both were run on x86_64 and x86_gcc2h, and the checksums of the loaded files were compared with the build before the tests. The images are ext2 and ext4 (`metadata_csum`, `flex_bg`), 64 MB with 4 KiB blocks. The results were the same on both systems:

| Test | Unfixed | Fixed |
|---|---|---|
| Removing, replacing and moving directories, also after a remount, with controls that must keep working | 49 of 184 checks right | 193 of 196 right |
| `e2fsck -fn` on the images of the directory tests | errors on 4 of 4 | clean, 4 of 4 |
| `e2fsck -fn` on the images where a large directory was removed and its blocks were used again | clean, 6 of 6 | clean, 6 of 6 |

The three wrong checks are another bug, which `main` has too: after a directory with 1500 files was removed on ext4, 4 of 200 new files have the contents of an old directory block after a remount. The fix is a separate change that is not submitted yet.

The unfixed build runs fewer checks, because some of them depend on a directory that it already lost.

Stress run in VMs, with a build that also has #2341, #2342 and three other ext2 fixes that are not submitted yet: 14 runs of stress-ng on ext4 and ext3 images of 1 GiB (`filerace`, `dir`, `rename`, `metamix`, `hdd`, one minute each, remounted after each run). There was no panic, the files that were there before kept their contents, and `e2fsck -fn` is clean on all images. 12 of 14 runs passed on x86_64 and 13 of 14 on x86_gcc2h. The others were the `dir` test, where `mkdir()` returned "Invalid Argument". That is a separate bug: with the fix for it added, all 14 runs passed on x86_64. That fix is not submitted yet either. There was no complete stress run with only this change.

Run on real hardware (laptop, x86_64): all 196 checks of the directory test were right, and `e2fsck -fn` was clean on all 10 images. Stress run there: `stress-ng` with `filerace` (3 times), `dir`, `rename`, `metamix` and `hdd`, 60 seconds each, on an ext4 and an ext3 volume of 1 GiB: all 14 runs and all 42 checks of the volume passed, without a panic, and `e2fsck -fn` found no errors on either volume. The build was `main` (7be645aa65) with this change, the other open ext2 changes and fixes that are not submitted yet, so this change was not tested alone there. The checksums of the loaded files were compared with the build before the run. The volumes were image files on the laptop's internal drive. The fixes that are not submitted yet include the ones for the two other bugs above.

Not tested: the error paths of a transaction that fails in the middle of a `rename()`.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


