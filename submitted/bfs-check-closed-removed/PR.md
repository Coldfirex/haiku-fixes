# bfs: do not free a deleted file while it is being checked

If a deleted file that is still open is closed while `checkfs` runs, `checkfs` reports a huge number of blocks that could be freed, and a repair leaks the blocks of the file until the next repair. This fixes both.

**This must be merged after #2073.** Without #2073, a repair can leave a stale entry in the list of removed inodes, and the nodes that this change frees at the end of the check could run into it.

## What is wrong

A check also visits deleted files that are still open, and takes a reference to each when it starts. It released that reference right after the visit. If the file had been closed in the meantime, this was the last reference, so BFS freed the blocks while the check went on. The check's own bitmap already had them in use, and a repair wrote them back as used, although no file owned them anymore. The same goes for deleted directories and attribute directories.

## What changes

`FileSystemVisitor` keeps the references to all removed nodes until `Stop()`. A node that was closed in the meantime is deleted then, after the check is done with the bitmap, as if it had been closed a bit later. The cost is one `block_run` (8 bytes) for each node that is deleted but still open when the check starts, and their space is freed at the end of the check instead of during it.

## Revert plan

Revert the commit. Nothing on disk changes, and nothing else depends on it.

## How this was tested

Change class: file system. Tested in VMs only so far, on file system images; there was no run on real hardware.

The tested build had three independent BFS fixes in it: this one, and the ones for deleted files that are closed during a check, removed indices in a check, and renames into a removed directory. It was compared with `main` (7be645aa65) on the same VMs (x86_64 and x86_gcc2h), and the checksums of the loaded files were compared with the build before each run.

A test program deletes files, directories, attributes, and attribute directories that it holds open, and closes them before, during, or after a check or a repair. It also closes them while the real `checkfs` runs.

| The same on x86_64 and x86_gcc2h | `main` | This change |
|---|---|---|
| Closed during the check or repair, 29 cases | 29 wrong | 0 wrong |
| Closed before or after it, 48 controls | 0 wrong | 0 wrong |

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm
