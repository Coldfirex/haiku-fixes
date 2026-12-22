# bfs-index-stale-entry

BFS: after a crash while a file was open, its size/last_modified index entries stay behind the inode for good.
TODO entry "BFS: size/last_modified index behind the inode after a crash" (claimed by perf-scaling 2026-12-17).

## Cause (code reading, main f975fabb3d)
The indices are updated in bfs_free_cookie() with Inode::OldSize()/OldLastModified() (memory). A growing write commits the new
size to the inode at once. After a crash with the file open, the inode on disk is ahead; after replay fOldSize = Size() (new),
so the next update removes the new value: B_ENTRY_NOT_FOUND, INFORM "Could not find value in index", and the entry under the
old value stays. RemoveSize() at deletion has the same problem, which leaves an entry for a removed inode.

## Fix (branch bfs-index-stale-entry, e85b9df6b9 on main f975fabb3d, Index.cpp/.h +41)
For "size" and "last_modified" only: when the old key is not found, walk the index and remove the entry whose value is the inode ID
(Index::_RemoveByValue()). Costs one walk of the index, only in that case.

## Duplicate check, 2026-12-17
RenkuOS PRs (searched "Could not find value in index", "index stale size last_modified"): none; #1494 (mine, open) is about
indexing a node removed while closing, another bug. Haiku master: same INFORM, no fallback. air/OS, R5OS: no fallback.

## Test plan
Scratch BFS volume, file in the size index with size S, open it, grow it, sync, hard reset while open. After replay:
query size==S finds the file (stale). Append and close: without the fix the stale entry stays (query still finds it);
with it, query size==S finds nothing and size==<new> finds the file. Both architectures; checkfs -c after.

## VM 108 (x86_64, SSD), 2026-12-17: the fix removes the stale entry, stock keeps it
bfsidx.sh: bfs built from perf-main 4641666a1f (the source of the 2914 package; bfs from current main needs
block_cache_set_num_blocks, which that kernel lacks: a first try panicked "did not find any boot partitions")
with and without the fix (cherry-pick 32d9535ef6, same diff), packed into the 2914 package with only bfs
replaced, md5 checked after the restart. Per round: new BFS volume, file of 1234 bytes closed, reopened, grown by
200000 bytes, synced, kept open; hard reset; after the replay query size==1234 and size==<new>, append 1000
bytes and close, query again.
- fix, 2 of 2 rounds: after the crash size==1234 still finds f (the inode is ahead of the index, expected);
  after the close size==1234 is empty and size==202234 finds f. Syslog: "Could not find value in index",
  then "Removing stale index entry of inode 524291" for size and last_modified.
- stock, 2 of 2 rounds: after the close f is found by BOTH size==1234 and size==202234: the stale entry stays.
Not yet: checkfs (this run ran it after the unmount, which checkfs does not support; a rerun with checkfs on
the mounted volume is running), x86 gcc2 VM 109.
Evidence: evidence/run1-108-*.txt (syslog lines in them are cumulative across rounds), bfsidx.sh, bfsidx-remote.sh.

## VM 108 rerun with checkfs on the mounted volume, 2026-12-17: same result
fix 2 of 2: stale entry gone after the close; stock 2 of 2: f found by both size==1234 and size==202234.
checkfs -c exit 0 and a clean report (0/0/0, 8 nodes, 4 indices) for all four, stock included: checkfs does not
check index contents, so it cannot see the stale entry. Evidence: evidence/run2-108-*.txt.
Next: x86 gcc2 (VM 109), then REVIEW.md, PR.md.

## Completeness review and REVIEW.md check, 2026-12-18
- Paths: all size/last_modified changes go through Index::Update(): UpdateSize/UpdateLastModified (close),
  RemoveSize/RemoveLastModified (delete, old value = OldSize()/OldLastModified(), which after a restart is
  the inode's on-disk value, so a stale entry is missed there too: round 2 of the tests now deletes after the
  crash and creates a new file that may reuse the inode number). Name index and attribute indices untouched:
  their keys are written in the same transaction as the inode.
- Status: on update, Insert() overwrites status, so nothing changes. On removal, stock returns
  B_ENTRY_NOT_FOUND when the entry is not found; with the fix B_OK once the stale entry is removed, and
  B_ENTRY_NOT_FOUND as before when there is no entry at all. No new error case.
- Iterator: returns right after tree->Remove(), the iterator is not used after the tree changed. Buffer
  MAX_INDEX_KEY_LENGTH + 1 as in Inode.cpp's attribute walk; keys here are 8 bytes. Remove(key, length, id)
  removes only the (key, this inode) pair, duplicates of other inodes stay.
- Locks: runs inside Update() after Node()->WriteLockInTransaction(), same thread and transaction; the
  TreeIterator takes no lock of its own (same use as elsewhere in bfs). No hang in the crash tests.
- Cost: a full walk of the index, only after "Could not find value in index", i.e. once per file hit by a crash.
- 32/64-bit: ino_t/off_t compare, B_PRIdINO in the message; 32-bit run queued on VM 109.
- REVIEW.md: 2 files +42, one driver, on-disk format unchanged (only removes an entry that should be gone);
  file system = high risk: both architectures, crash reproducer before/after, revert plan in PR.md.
  Lines within 80 columns, trailers present, no code from elsewhere.
- Real hardware: not needed for an index logic change that VM hard resets reproduce exactly; say so in PR.md.

## VM 108 run 3, deletion after the crash, 2026-12-18: stock finds an unrelated new file
Round 1 as before (append + close), round 2: after the crash delete f, create g (4 bytes), query.
- stock round 2: g reused inode 524291; size==1234 finds g (4 bytes). A query by size returns a file that
  never had that size, and will until the volume is reformatted.
- fix round 2: size==1234 empty, size==4 finds g; "Removing stale index entry" for size and last_modified.
- round 1 as in runs 1 and 2 (fix removes, stock keeps). checkfs -c exit 0, clean, in all four.
Evidence: evidence/run3-108-*.txt.

## VM 109 (x86 gcc2, spinning disk), 2026-12-18: same result as x86_64
bfsidx32.sh: kernel and bfs built in ~/perf32/tree from bfs-index-stale-entry (e85b9df6b9) and main f975fabb3d,
packed into the installed 2732 package (kernel a27d0286 for both, bfs fix 47f49cb8 / base 03eb478a), md5 checked.
- fix: round 1 stale entry removed at the close; round 2 (delete, new file g reuses inode 524291) size==1234 empty.
- stock: round 1 f found by both sizes; round 2 size==1234 finds g (4 bytes).
- checkfs -c exit 0, clean, in all four. Evidence: evidence/run4-109-*.txt, bfsidx32.sh.
Left before the PR: a soak of the fix build (normal path unchanged, but file system = heavy stress rule).

## Soak, VM 109 (x86 gcc2), 2026-12-18: fix build, 3 rounds
bidxsoak.sh: the 32-bit fix build (bfs 47f49cb8), one BFS scratch volume, per round stress-ng --hdd 2 --dir 1
--rename 1 --open 1 (fallocate not available on Haiku) for 5 min, hard reset, then a size-index check (every
file found under its size, no query returns a file of another size or a missing file) and checkfs -c, full output.
- index problems 0 in all 3 rounds; the fallback ran once ("Removing stale index entry of inode 2097237").
- checkfs exit 0, 0 not allocated, 0 already set, all rounds. "Could be freed" grew 13730 -> 22481 -> 41504:
  blocks of files deleted while open, lost at the resets; a known stock leak (fuzz/bfs/hard-resets-32bit/STATUS:
  51300 blocks with stock in leak.pl). Same soak with the stock bfs is next, to show it is unchanged.
Evidence: evidence/soak-109-fix-*.txt, bidxsoak.sh, bidxsoak-remote.sh.
Stock soak (same script, bfs 03eb478a): index problems 0 (no stale entry arose), checkfs exit 0, 0/0,
"could be freed" 25628 -> 41267 -> 59549: the leak is stock and not made worse by the fix.
Evidence: evidence/soak-109-stock-*.txt.

## Submitted 2026-12-18 as RenkuOS/Source#1614
Rebased onto main 1bc93cc89c (no bfs change since f975fabb3d; range-diff "="), merges cleanly with #1494 and #1507.
Duplicate search repeated before posting: none.

## Review by 12akakor, 2026-12-22 (issuecomment-7938911131): approve once a real-hardware run is added (§4)
Non-blocking: (a) a number for the index walk (journal locked) on a volume with a few hundred thousand files on a
hard disk; (b) an error while walking a damaged index made the update (close, ftruncate) fail: ignore walk errors,
pass on only Remove() errors.
Change for (b): commit 8452981bc3 on the PR branch (not pushed yet): _RemoveByValue() logs a failed walk and returns
B_ENTRY_NOT_FOUND (the old behaviour); only tree->Remove() errors are returned.
Tests: idx2-remote.sh (crash test with N small files first; timed first append+close after the replay = the walk,
and a second one = no walk). VM 110 x86_64 A/B queued (main 4e920a21cf vs + both commits; round 1: 300000 files,
crash by hreset = poke port 0xcf9 write, no sync; round 2: qm reset, delete case). Then: 32-bit (VM 109, spinning
disk, 300000 files: the timing on a hard disk), and the laptop (real hardware: hreset, USB hard disk partition).

## VM 110 x86_64 A/B with the review change, 2026-12-22 (evidence/vm110-hreset-300k-2026-12-22.txt)
Builds proven by source counts and md5 (bfs 8528416a base, e8071580 fix; same kernel 644e65b2, fat d9ca9897).
- Round 1 (300000 files, crash by hreset): base keeps the stale size==1234 entry for f after the append + close; fix
  removes it ("Removing stale index entry of inode 524291" in the syslog). First append + close after the crash
  (the walk, journal locked): 1800 ms with the fix (base 20 ms: no walk); second one 12 ms. Virtual disk on the
  shared host pool: the spinning-disk number comes from VM 109.
- Round 2 (qm reset, then delete f and create g): base, the stale size==1234 entry now points at g (the inode was
  reused): a query for size 1234 returns a 4-byte file. Fix: no entry.
- checkfs exit 0 on the scratch every round and on /boot after each build (checkfs does not check indices).
- hreset: after each round-1 crash the VM was still running (no qm reset), with 1 new boot banner and uptime 0:00:
  the poke port 0xcf9 reset works, no sync. No PANIC in the serial log.
Next: VM 109 32-bit (queued), then the laptop (needs the user's OK for the software hard reset).

## Laptop (real hardware) crash test A/B, 2026-12-22 (evidence/laptop-hreset-300k-2026-12-22.txt)
Files proven loaded by md5 (kernel 644e65b2; bfs 8528416a base / e8071580 fix; fat d9ca9897). 8 GiB BFS partition of
the USB hard disk, 300000 files (size==42 query: 3000 entries, so the index is full). All four software hard resets
(hreset, port 0xcf9, no sync) came back by themselves (uptime 0:00 each time).
- Round 1: base keeps the stale size==1234 entry after the append + close; fix removes it ("Removing stale index entry
  of inode 349677"). First append + close after the crash (the walk, journal locked): 4254 ms with the fix on the USB
  hard disk (base 16 ms, no walk); second one 12 ms. This is the number 12akakor asked for (non-blocking point a).
- Round 2: base, the stale entry points at the new file g after the delete (inode reused); fix: none.
- checkfs exit 0 on the partition every round, and on /boot 7 times (before, after every crash, after the restore),
  0 not allocated / 0 already set.
After: stock 3365 back (ea0c935c 8d4446d7 e0d219b7) + haiku_devel, USB disk whole-disk BFS fstest again.
Open: VM 109 32-bit run (queued twice, waiter stopped for low memory on the host PC both times), then push 8452981bc3.

## MERGED 2026-12-22 (ec53179940, head 497f2632e1) before the review follow-ups were pushed
Not in the merge: the real-hardware run (laptop, above) and the walk-error change 8452981bc3 (non-blocking point b).
## VM 109 32-bit (x86 gcc2) crash test A/B, 2026-12-22 (evidence/vm109-32bit-hreset-300k-2026-12-22.txt)
Builds with both commits (bfs 9631a5b7 base / e1f852d3 fix, kernel 1ab42eb5), proven by md5 and source counts
("Could not walk" 1 in fix). Spinning disk scratch, 300000 files (size==42: 3000). Round 1 (hreset, poke 0xcf9, no
sync): base keeps the stale size==1234 entry [f] after append+close; fix: []. First append+close after the crash (the
walk, journal locked): 2416 ms with the fix (base 25 ms, no walk); second 18 ms. Round 2 (delete f, create g): base
size==1234 -> [g] (reused inode); fix []. checkfs exit 0 (0/0/0) every round, /boot exit 0 after each build.
Follow-ups: (1) "Howdy!" comment on #1614 with the hardware and 32-bit numbers; (2) small PR with 8452981bc3 on main.
