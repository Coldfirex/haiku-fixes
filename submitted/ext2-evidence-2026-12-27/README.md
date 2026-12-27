# ext2: test results of 2026-12-27 for all eight fixes together

- main = 7be645aa65, fixed = main + all-fixes.diff (these branches: ext2-directory-removal-v3, ext2-discard-blocks, ext2-init-block-group, ext2-inline-extent-checksum, ext2-restore-counts-on-abort, ext2-extent-index-writable, ext2-sync-journal, ext2-extent-length)
- VM 108: x86_64, VM 109: 32-bit (x86_gcc2, kernel built with the modern compiler). stock-*: stock 4281 in a laptop guest (TCG).
- The loaded kernel and ext2 add-on were checked by md5 before every run.

| Run | Directories, reuse | Full disk, block groups | Fragmented files | Sync | 400 MB file |
|---|---|---|---|---|---|
| fixed, VM 108 | 196 of 196 | 20 of 20 | 9 of 9 | 10 of 10 | 2 of 2 |
| fixed, VM 109 | 196 of 196 | 20 of 20 | 9 of 9 | 10 of 10 | 2 of 2 |
| main, VM 109 | 49 of 184 | 13 of 20 | panic | not reached | not reached |
| main, VM 108 | panic in rename (cause not traced) | not reached | not reached | not reached | not reached |
| stock guest | not run | not run | whole files unreadable after a remount, then panic | files lost after the 2nd sync, panic at unmount | see below |

e2fsck -fn of all 26 images left by the fixed version on VM 108, and of all 26 from VM 109: clean.

Gaps: no real hardware, no long stress run, no write errors. A 400 MB file written 1 MB at a time was right on stock; resized first, stock panics (stock-e2big-panic.txt), and the fixed version is still to be tested that way.
