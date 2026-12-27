# bfs: do not move a file into a removed directory

Moving a file into a directory that was just removed, but is still in use, succeeds on BFS, and the file is lost. This makes the rename fail with `B_ENTRY_NOT_FOUND`, and the file stays where it was.

## What is wrong

`bfs_rename()` does not check whether the target directory was removed. That happens when the directory is still the current directory of a process, or when it is removed between the lookup of the path and the rename. The new entry is then in a directory that no path leads to, and that is deleted when it is closed. The file is gone, and its blocks stay in use until a `checkfs` repair.

## What changes

`bfs_rename()` returns `B_ENTRY_NOT_FOUND` if the target directory is removed. It checks this after it has locked both directories, so that the directory cannot be removed after the check. `Inode::Create()` has the same check for new files. The cost is one flag test per rename.

## Revert plan

Revert the commit. Nothing on disk changes, and nothing else depends on it.

## How this was tested

Change class: file system. Tested in VMs only so far, on file system images; there was no run on real hardware.

The tested build had three independent BFS fixes in it: this one, and the ones for deleted files that are closed during a check, removed indices in a check, and renames into a removed directory. It was compared with `main` (7be645aa65) on the same VMs (x86_64 and x86_gcc2h), and the checksums of the loaded files were compared with the build before each run.

The test moves a file into a removed directory that is still in use. Then, for 20 s, one process removes and creates a directory while another moves files into it. Each was done three times.

| | x86_64 `main` | x86_gcc2h `main` | This change, both |
|---|---|---|---|
| Moved into a removed directory | lost in 3 of 3 | lost in 3 of 3 | refused in 3 of 3, file still there |
| Files lost in 20 s of the race | 5756, 3780, 3340 | 8322, 9006, 11140 | 0 in all six runs |
| Blocks `checkfs` could free after it | 13561, 9609, 8729 | 18695, 20061, 24331 | 0 in all six runs |

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm
