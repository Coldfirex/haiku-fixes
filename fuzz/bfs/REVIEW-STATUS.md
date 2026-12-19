# BFS fuzz branches: completeness review (2026-12-14)

Checked for each branch: similar code elsewhere (siblings), error paths,
locks, 32/64-bit, the boot loader (it compiles BPlusTree.cpp with
_BOOT_MODE), style (80 columns, tabs, CRLF kept), comments. Haiku master has
the same code for every one. No open or merged RenkuOS PR touches these
places (BFS PRs #964, #994: no overlap).

| branch | result |
|--------|--------|
| bfs-superblock-check | ok. The boot loader does not call disk_super_block::IsValid(). noindex/Initialize zero runs and the log positions (block numbers, taken modulo the log size) covered after the initialize regression. |
| bfs-block-range | ok. IsValidBlockRange() compares with NumBlocks() - count (no overflow). The B+tree check is under !_BOOT_MODE; the boot loader does not include CachedBlock.h. Trim() now returns SetTo() errors. |
| bfs-allocated-size | ok. Stream sizes bounded by the volume (no holes in BFS), short symlinks exempt; AllocatedSize() no longer divides by 0. |
| bfs-btree-node-size | ok. BFS and BeOS only write 1024-byte nodes. |
| bfs-inode-small-data | ok. IsLast() checks the position first; Size() >= header + 4, so the loop ends. Names are written with strcpy() and read with strcmp() everywhere, so the terminator check only refuses what the code already over-reads. VM 108's boot volume (448k files) mounts and checks clean with it. |
| bfs-index-tree | ok. |
| bfs-btree-duplicates | ok. All three fragment index users checked; CountDuplicates() (also in the boot loader) returns 0 for damaged counts; _FindInternal() keeps the order. |
| bfs-btree-remove-key | ok. |
| bfs-visitor-vnode-refs | ok. |
| bfs-visitor-dir-cycle | ok. ~FileSystemVisitor() calls Stop() (frees the set); "." and ".." are skipped before; about 1 MB per 31k directories, only during checkfs. |
| bfs-checkblocks-bound | ok. |
| bfs-grow-failure-count | ok. |
| bfs-inode-self-run | ok. |
| bfs-btree-walk-bound | CHANGED in review (f0a1765818): _MaxNodes() bounded nodes by the stream's file size; a node past it can still be read (CachedNode checks the header's maximum size, FindBlockRun() any allocated block), and Volume only prints "B+tree header size doesn't fit file size" and goes on, so a healthy walk could have stopped early on such a volume. Now: the header's maximum size, at most the stream's allocated size. Boot loader: Stream is a bfs_inode, so _MaxNodes() reads data directly there (#if _BOOT_MODE). fix16 clean (regress, init matrix, replay of all images, rr). |
| bfs-inode-alloc-in-use | ok. get_vnode_removed() takes sVnodeLock (read) just before new_vnode() takes it; checked whether published now or later; the destructor frees the run in the aborted transaction. |
| bfs-reserved-repair | ok. Group index < group count (reserved blocks are on the volume); uint16 start as in the existing code; read-only path unchanged. |
| bfs-treecheck-levels | CHANGED in review (ab650e55f3): with the limit at least 1, a header declaring 0 levels no longer counted an error at the root; the level check now also compares with the declared count, as before. |

Boot loader (2026-12-14, laptop, own clone of main df460eb581 + bfs-all19 =
all branches but 12, incl. R and S; applies cleanly): x86_64 haiku_loader.efi
builds and links; the loader's BPlusTree.o (_BOOT_MODE) compiles under
-Werror; x86_64 bfs add-on builds (3a7e2316). The VMs boot with SeaBIOS, so
the BIOS loader (x86, built on VM 109) and a boot test there are still to do;
 a quick kernel round on the new nightly (hrev60072+2732);
REVIEW.md (PlanAndGovernance) checks per PR when the PR texts are written.

## Filerace branches (2026-12-14)

| branch | result |
|--------|--------|
| bfs-free-cookie-deleted (R, e0b25c9f79) | ok. Only bfs_free_cookie() checks IsDeleted() before it holds the lock; bfs_write_stat() checks again after it relocks, and holds the journal lock meanwhile, so Inode::Remove() cannot run; bfs_write()'s check only decides a notification. Trimming of the removed inode is kept (its blocks are freed with it anyway). Same lines as my open PR #994 (disk-full index updates), which does not cover this: whichever merges second is rebased; with #994's trim-then-restart, R's check after the trimming covers that second gap too. No other RenkuOS PR; Haiku master has the same code. |
| bfs-abort-used-blocks (S, 0030b743be) | ok. used_blocks changes only in BlockAllocator (Allocate*, Free) inside a transaction (journal lock), at mount (recount before any transaction) and in CheckVisitor (in its own transaction). The count is saved only where a cache (sub)transaction really starts; a reused transaction keeps -1 and never restores. Nested separate sub transactions (during listener notification) save and restore their own. off_t: same on 32/64-bit. Not in the boot loader; bfs_shell builds it (fix17 clean). Makes the count part of bfs-grow-failure-count (12) unnecessary: plan to drop 12. No RenkuOS PR (searched used_blocks, free_cookie, index); Haiku master has the same code. |

## Overlap: bfs-abort-used-blocks (S) and headless-boot's bfs-journal-ioerror-1448 (2026-12-15)
Both touch Transaction (Journal.h) and Journal::Lock/Unlock. Read, not tested
together: S saves used_blocks only after the transaction started (a refused
one keeps -1) and restores only if !success. Their branch adds an abort for a
too large transaction (B_BUFFER_OVERFLOW) and sets success = false in
Unlock(): S's restore must come after that, and _TransactionDone()'s early
return must not skip it. A failed log write keeps success = true there: no
restore. Whoever submits second rebases and reruns both tests.

## R5OS PR #5512 overlaps our fuzzing branches (open, seen 2026-12-15)
"BFS survives broken folders, checkfs checks indices": bounds B+tree walks and
duplicate chains (our bfs-btree-walk-bound, now 3a96f484be, which also covers
insert/remove), key removal (our bfs-btree-remove-key), small_data, parent and
attribute bounds (our bfs-inode-small-data). Compare each before the PRs and
name it under "Other systems". c15 found the insert loop; c15 image and all
saved hangs finish with fix18 and later.

## X and the double indirect port (2026-12-15)

| branch | result |
|--------|--------|
| bfs-file-map-unaligned (X, c5f16dd841) | ok by reading. Only caller is the kernel's file map, which asks below the file size; no other file system here has the same rounding. No locks, no 32-bit types involved (off_t). |
| bfs-double-indirect-port (6ff1a2c270) | ok by reading. Freeing at level 0 only when the whole array lies past the size; max only goes down, and both levels set the same value; _AddBlockRun() accepts rest = NULL; NeedsTrimming() still trims if the size is below the range. Inode.cpp is not in the boot loader. |

PR drafts in prs/. Open: x86_64 tests, real hardware.

## REVIEW.md (PlanAndGovernance), X and the double indirect port (2026-12-15)
- Intake (1): Signed-off-by, Assisted-by, summary, test section: present.
  Port: Ported-from + Ported-from-license (MIT) present.
- Size (2): far below 400 lines each, one logical change each.
- Class (3, 4): file system write path = high risk: two approvals, revert plan
  (present), stress run (done on 32-bit), REAL HARDWARE: missing, laptop
  queued. The same holds for every BFS branch that changes a write path.
- Section 9: error paths, locks, lifetimes, integer width, byte order checked
  by reading, see above; no public ABI change.

## Each branch alone (VM 109, 2026-12-15)
bfs add-on (kernel), hybrid tree configured x86_gcc2 + x86, base d2b9176d6e:
the base and all 20 branches build, rc 0, no warnings from the bfs sources,
every binary different (so each change was really in its build). The 20 are
all branches in the table above except 12 (dropped), plus R, S, the double
indirect port and X. x86_64 and the BIOS loader per branch: not done.

## Test merge bfs-all21 (1dc25658ef, 2026-12-15)
bfs-all19 LACKED bfs-allocated-size (left out by mistake; bfs-all to bfs-all17
had it), so what was tested with bfs-all19 (x86_64 loader and add-on build)
did not include it. It also had no PR draft; added. The bfs_shell fuzz builds
had it. bfs-all21 has all 20 branches, checked line by line against each diff;
fuzz campaign c18 and a soak with hard resets on VM 109 use exactly this merge.
Campaigns c16 (fix19) and c17 (fix20): 80000 images each, no findings.

Soak of bfs-all21 on VM 109 (nightly kernel 5106ec28, bfs b265fe0a, no jam
warnings): 120 of 120 cycles clean (40 each at 2, 1, 4 KiB). Hard resets:
12 rounds, 572 MB synced data, 0 wrong bytes, checkfs clean. Logs in all21-logs/.
Round 9: VM up with idle CPUs but no network after the reset: one
DHCP_DISCOVER, then no further DHCP, DAD or SLAAC line (the other five boots in
that log got an offer). Probably the "Network stack: deadlock at boot" entry in
TODO.md, not proven: I reset the VM without taking backtraces. After that
second reset the round 9 disk was checked and is correct.

## Current main, other projects (2026-12-15, RenkuOS main ee10160f62)
Each patch dry-run against the BFS sources of RenkuOS main, haiku/haiku,
airos-works/haiku and R5OS (distro/kernel over haiku/):
- RenkuOS main: all apply except bfs-free-cookie-deleted: #994 (merged
  2026-12-15) changed that function. Reworked as bfs-free-cookie-deleted-v2
  (53da6c7c18): #994 ends the first transaction after trimming and locks the
  inode again, so the check now comes after that. MUST be tested again
  (filerace).
- Fixed or partly fixed elsewhere: super block (air/OS, R5OS: log and root
  runs; Haiku: group shift <= 16), node size (R5OS), double indirect (both).
- bfs-block-range: the hunks in air/OS BlockAllocator.cpp/CachedBlock context
  and R5OS kernel files do not apply; not read in detail for air/OS.
- All others: same code everywhere; R5OS PR #5512 (open) covers walk bounds,
  _RemoveKey and small_data.
Test merge on current main: bfs-all-main (20 commits, no conflicts; differs
from bfs-all21 only in bfs-free-cookie-deleted). Use THIS for x86_64 and the
laptop. c18 (bfs-all21): 80000 images, no findings. Dropped: branch 12
(bfs-grow-failure-count), replaced by bfs-abort-used-blocks.

Results on current main (VM 109, real 4 GB disk, 2026-12-15; plain bfs
6a452628, with all 20 23363e49; 0 warnings): disk-full 24 of 24 cycles right for
both, so that test does NOT show finding S; filerace 3 x 90 s: plain 827-1118
index misses per index and run, fixed 0; checkfs clean for both, so filerace
does not show S on main any more either. Likely because #994 commits the
trimming on its own (not checked).
S still exists on main: b2.sh with bfs_shell (main + bfs-checkblocks-bound,
which ASan needs): 4000 used blocks reported, 4047 right; with S 4047.

BIOS boot loader (VM 109, 2026-12-15): haiku_loader.bios_ia32 from main's bfs
sources (ee10160f62, other sources d2b9176d6e) + all 20 fixes builds, no
warnings from bfs; installed as a package (kernel/lx.sh), 3 of 3 boots from the
BFS boot volume after hard resets. Kernel round 6 (kernel/kr6.sh,
109-r6.log), bfs 23363e49: mkfs 8 of 8, 108 of 113 images finish, the other 5 are
the same "BFS panics!" KDEBUG stops as in rounds 2-5 (checkfs 2, query 3).

PR branches (local, 2026-12-15): pr/<name>, one commit each on RenkuOS main
ee10160f62 (bfs-visitor-dir-cycle: two, on top of bfs-visitor-vnode-refs). All
20 together give exactly the tested tree (bfs-all-main, empty diff). No line
over 80 columns, trailers present, PR titles = commit subjects. Patches next to
each draft: prs/<name>/<name>.patch; they replace the ones in patches/.

## Real hardware (2026-12-15): laptop XPS 15 9560, x86_64, USB disk Seagate Backup Plus Slim (0bc2:ab26, 2 TB), kernel hrev60072+2732
| test | nightly bfs e4be21fa | main's bfs + 20 fixes 17ece6c3 |
|---|---|---|
| small files, 1 KiB blocks, 60 cycles | cycle 24: 455 wrong bytes (same file and place as on VM 109) | 60 of 60 clean |
| filerace 90 s, misses size / last_modified | 222/238, 165/176 | 0/0 in 3 runs |
| large files, 2, 1, 4 KiB, 30 cycles each | not run (known panic at unmount) | 90 of 90 clean |
checkfs clean everywhere except that the lost bytes are not reported. First
attempt discarded (my script took "failed page writes 0" for a failure).
Laptop put back on the nightly package, USB disk formatted as fstest again.

## All results on current main (2026-12-15)
x86_64 VM 108, bfs 17ece6c3 = main ee10160f62 + 20 fixes, nightly 2732 kernel:
120 of 120 cycles (2, 1, 4 KiB), filerace 3 runs 0 misses, disk full 24 of 24,
13 hard resets with 763 MB of synced data, 0 wrong bytes, checkfs clean. 113
images: 108 finish, the same 5 as on VM 109 stop in "BFS panics!". mkfs 8 of 8.
2 boots came up without network (stack deadlock, see TODO.md), not bfs.
Fuzzing c19 (bfs_shell from the same sources): 80000 images, 0 findings (c19/).
Build on the laptop: bfs add-on identical to the tested one (md5 17ece6c3);
haiku_loader.efi builds and links with all 20. Not boot tested (the VMs use
SeaBIOS; the BIOS loader was).

## Submitted 2026-12-15
20 PRs, #1492-#1496 and #1498-#1512 (order: submitted/README.md), folders in submitted/.
#1512 is stacked on #1511. headless-boot rebases bfs-journal-ioerror-1448 on #1495.
Still open: T (VFS recursion), image-file deadlock, U (negative inode ids).

2026-12-19: U solved. Index misses ("Could not find value in index size/last_modified") = the bfs_free_cookie() race of open PR #1494 (0 misses with it, 39 in 8 rounds without). Bad inode ids (kernel stack addresses) = bfs_create() caching the unset id of a failed create: new fix bfs-create-entry-cache (../../bfs-create-entry-cache/STATUS).
