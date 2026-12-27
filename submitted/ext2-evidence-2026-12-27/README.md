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

Gaps: no real hardware, no long stress run. A 400 MB file written 1 MB at a time was right on stock; resized first, stock panics (stock-e2big-panic.txt), and the fixed version is still to be tested that way.

## Second round, 05:36 to 06:07
- all-fixes-10.diff = the eight fixes with a new version of ext2-sync-journal, and ext2-write-hole. VM 109: 246 of 246 right (vm109-fixed-10.txt), including a 400 MB file that is resized first, and writes into a hole; e2fsck -fn of all 27 images: clean. VM 108: also 246 of 246 right (vm108-fixed-10.txt), all 27 images clean.
- Forced write errors (scripts/e2inj.sh, forced-errors-test-build.diff has the test-only code that fails some writes and ends every transaction at once), VM 108: with block-cache-discard-write-error, 4567 errors forced, 6 of 6 right (e2fsck -fn reports errors in the images of this test, see "count of unused inodes" in IN-PROGRESS.md: another bug, not from the write errors); without it, panic in block_cache_discard(): "ASSERT FAILED block->previous_transaction == __null". One run each, x86_64 only.

## Third round
- vm109-fixed-13.txt: 13 fixes, x86_gcc2h: 254 of 254 right, e2fsck found nothing in 33 images. Without the file map fix.
- vm108-fixed-14.txt: 14 fixes, x86_64: 256 of 256 right, 34 images clean. With the file map fix, and the hole fix before its last review changes.
- stock-cut-append.txt: files truncated inside a block and appended to on stock 4281: 16 of 20 right after a remount.
- Still to run: x86_gcc2h with the file map fix, and both VMs with the final hole fix.
- stock-fragmented-holes.txt: a file with 1000 extents and holes on stock 4281: 339 of 1000 data blocks right, then a panic after overwriting one. (stock-fragmented.txt is about another bug, #2334.)

## Fourth round, final versions (all-fixes-16.diff)
- vm109-fixed-16.txt: x86_gcc2h: 292 of 292 right, 40 of 41 images clean; the image of e2zlen.sh keeps its damaged extent on purpose.
- vm108-fixed-16.txt: x86_64: 292 of 292 right, images as on vm109.
- Stock 4281: stock-append-after-hole.txt (panic), stock-last-group.txt (volume read-only after removing a file), stock-unused-inodes.txt (files right, but e2fsck reports wrong unused inode counts), stock-mounted-image.txt (panic).
- PRs: #2338 file map offset, #2339 hole length, #2340 extent join, #2341 last group, #2342 unused inodes.
- stock-fragmented-holes.txt: run again with a second file that starts with a hole (19 of 20 right). stock-shorten-hole-data-loss.txt (scripts/e2shr.sh): files with blocks 0-9, a hole of 2 blocks, and blocks 12-29, shortened to 5 blocks: only 3 blocks are left, without an error (0 of 20 files right).
- main-unfixed.txt: `main` 7be645aa65 without the fixes, x86_64: same failures as stock 4281 for cut and append (16 of 20), last block group (read-only), shortened files (0 of 20), and unused inodes (e2fsck). Files with fragmented holes were not run on it.
- stock-extent-without-length.txt (scripts/e2zlen.sh): stock 4281 changes the size to one inside an extent stored with a length of 0, and does not end if the size is before it.
- stock-equal-hashes.txt: x86_64, stock 4281, scripts/e2eqh.sh: ext4 directories with two names that have the same hash; names made with scripts/eqh.pl. 3 right, 4 wrong.
- stock-emptied-directories.txt: x86_64, stock 4281, scripts/e2emp.sh: directories whose blocks get empty.
- vm108-fixed-17.txt, vm109-fixed-17.txt, all-fixes-17.diff: the 16 fixes and the directory checksum fix (#2348): 295 of 295 right on both; 42 of 43 images clean, the image of e2zlen.sh keeps its damaged extent on purpose.
- stock-long-name.txt: x86_64, stock 4281, scripts/e2ln.sh: names after one with 255 bytes: 2 right, 5 wrong.
