<!-- DRAFT: laptop restore pending. Branch bfs-check-report-entry 3b1e0cac5b on main 76688df9fd. -->
bfs: report a directory entry that can't be opened under its own name

When `checkfs` meets a directory entry whose inode can't be opened, it printed "could not be opened" under the name and inode number of the *next* entry that could be opened. Several such entries in a row showed up as one line, and the last ones of a directory were shown under the directory itself, or not at all.

`FileSystemVisitor::Next()` called `OpenInodeFailed()` for such an entry and then went on to the next one. `CheckVisitor::OpenInodeFailed()` fills in the entry's name, inode number and error and returns `B_OK`; the next `VisitInode()` overwrote the name and inode number, but the error stayed set. Now `Next()` returns after `OpenInodeFailed()`, so `checkfs` gets this entry, and the next call goes on where the iteration was. `checkfs` and `bfs_shell`'s `checkfs` don't count such an entry as a file, since its type is unknown. Before, it wasn't counted at all, so the totals stay the same.

## Found by / Standard / Other systems

- **Found by:** after hard resets of a VM, `find` counted 132 names it could not read where `checkfs` showed 58, under the wrong names.
- **Standard:** none; `checkfs` is our own tool.
- **Other systems:** e2fsck (pass 2) and FreeBSD's `fsck_ffs` report each bad directory entry with its own name and inode number. Haiku, AirOS and R5OS have the same code as RenkuOS here.

## Revert plan

Revert the commit; nothing on disk changes. `checkfs` then names these entries wrongly again.

## How this was tested

A fresh BFS with `d/f01` to `d/f10` and a subdirectory `d/g`; the inode blocks of `f03`, `f04` and `f10` zeroed on the device while unmounted (script in the PR's hf folder). `find d` names exactly those three ("Bad data").

| | x86 gcc2 VM | x86_64, real hardware |
|---|---|---|
| before | `f05 (inode = 1048586)` and `g (inode = 1572864)`, could not be opened | the same |
| after | `f03 (inode = 1048584)`, `f04 (inode = 1048585)`, `f10 (inode = 1048591)`, could not be opened | the same |

- Real hardware: Dell XPS 15 9560 laptop, USB disk.
- Kernel and BFS from main 76688df9fd with and without the commit, md5 of the loaded files checked after each restart. The test systems run older nightlies (hrev60072+2732 and +3092), whose libbe the disk-system add-on built from main does not fit; for the test, the add-on was built from the source of those nightlies with this commit's change to `BFSAddOn.cpp`, which applies unchanged.
- "files 8" before and after; `checkfs -c` exit status 0 in all cases.
- Soak with the change (`stress-ng --class filesystem --seq 0 -t 15s` on a fresh BFS, which formats and checks through the changed add-on): x86 gcc2 VM 62 passed, 0 failed; laptop 248 passed (8 instances each), 0 failed; `checkfs -c` 0 not allocated, 0 already set, 0 could be freed.
- Builds: 0 warnings, both architectures.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
