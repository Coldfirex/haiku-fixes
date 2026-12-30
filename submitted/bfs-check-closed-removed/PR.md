# bfs: do not free a deleted file while it is being checked

If a deleted file that is still open is closed while `checkfs` runs, `checkfs` reports a huge number of blocks that could be freed, and a repair leaks the blocks of the file until the next repair. This fixes both.

#2073, which had to go in first, is merged, and this is rebased onto it.

## What is wrong

A check also visits deleted files that are still open, and takes a reference to each when it starts. It released that reference right after the visit. If the file had been closed in the meantime, this was the last reference, so BFS freed the blocks while the check went on. The check's own bitmap already had them in use, and a repair wrote them back as used, although no file owned them anymore. The same goes for deleted directories and attribute directories.

## What changes

`FileSystemVisitor` keeps the references to all removed nodes until `Stop()`. A node that was closed in the meantime is deleted then, after the check is done with the bitmap, as if it had been closed a bit later. The cost is one `block_run` (8 bytes) for each node that is deleted but still open when the check starts, and their space is freed at the end of the check instead of during it.

## Revert plan

Revert the commit. Nothing on disk changes, and nothing else depends on it.

## How this was tested

Change class: file system. Tested in VMs on x86_64 and x86_gcc2h, and on a laptop (x86_64). All tests used file system images, no disk was written directly.

`main` (d99ace2bc2, with #2073) was compared with the same commit plus this change, on x86_64 and x86_gcc2h. Kernel and file systems were built from the same source each time, and the checksums of the loaded files were compared with the build before each run.

A test program deletes files, directories, attributes, and attribute directories that it holds open, and closes them before, during, or after a check or a repair. It also closes them while the real `checkfs` runs.

| The same on x86_64 and x86_gcc2h | `main` | This change |
|---|---|---|
| Closed during the check or repair, 29 cases | 29 wrong | 0 wrong |
| Closed before or after it, 48 controls | 0 wrong | 0 wrong |

The laptop ran the same test on the stock build (hrev60072+4281) and then on `main` (d99ace2bc2) with this change, with the same numbers: 29 wrong and 0 wrong, and no wrong controls on either.

The laptop also ran stress-ng (filerace, dir, rename, dentry, metamix) with this change on a 40 MB and a 1 GB BFS image, 16 runs of 50 seconds. After each run the image was mounted again: `checkfs` found nothing wrong, and 200 files written before were unchanged. There was no panic.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


