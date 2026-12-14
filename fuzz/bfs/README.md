# BFS disk image fuzzing (bfsfuzz)

Started 2026-12-14 (nvmm-audit session), after the BMessage, BArchivable and
package fuzzing.

## Why it matters

BFS reads its on-disk structures (super block, inodes, data streams, B+trees,
small data, the log) and uses their values as sizes, shifts, divisors, block
numbers and offsets. A damaged disk, or an image a user mounts (a USB stick,
a downloaded image registered with `diskimage`), reaches that code in the
kernel. There, an out-of-range block number is a `panic()` in the block cache
("invalid block number"), a division by zero or an overrun is a KDL, and an
endless loop hangs the volume.

## Harness

`bfs_shell` (fs_shell plus the BFS add-on sources, built for the host) is
built on Linux (VM 101) with AddressSanitizer and UBSan, so the kernel's
`panic()` (`fssh_panic`, which writes through NULL) and every overrun show up
as a crash with a stack.

* `setup.sh`: clones buildtools and RenkuOS/Source, builds jam, configures
  (`--host-only`, needs nasm and attr) and builds `bfs_shell` and `addattr`.
  musl's word-at-a-time string functions give ASan false positives; on the
  fuzz tree only, their `__GNUC__` fast paths are disabled with
  `!defined(__SANITIZE_ADDRESS__)`.
* `fuzzbuild-b1.diff`: the B1 fix (the same change as branch
  bfs-checkblocks-bound), in every fuzz build since c1.
* `fuzzbuild-strictput.diff`: fuzz build only (from fix5 on): fs_shell's
  put_vnode() of an unknown vnode panics like the kernel's (KDEBUG) instead
  of returning B_BAD_VALUE, except while unmounting (fs_shell, unlike the
  kernel, frees the root vnode before the FS's unmount() puts it). Without
  it the fuzz build missed finding I. Check: `build5b.sh` builds fix4 + this
  (strict4: both kernel panics reproduced, vnodes 8192 and 808) and fix5
  (clean); all 4 seeds clean with both.
* `mkseed.sh`: four seed images (1K blocks 8 MB and 4 MB, 2K 16 MB, 4K 24 MB)
  with fragmented files, small/medium/huge files, attributes (small, 2000
  bytes, int32), a 400-entry directory, a deep path, symlinks and an index.
* `bfsfuzz.py <bfs_shell> <iterations> <seed> <outdir> <images...>`: mutates
  a copy of a seed (bytes in non-zero blocks; 10% in the super block; 8/16/32/
  64-bit "interesting" values), runs a script (info, ls, listattr, cat,
  queries, `checkfs -c`, mkdir, cp from the host, touch, ln -s, mv, rm, rm -r,
  mkindex, sync, quit) through `bfs_shell <image>` with a 30 s timeout,
  classifies the result (PANIC with its message, ASan kind and first BFS
  frame, UBSan file:line and message, HANG, signal) and keeps 2 images and
  logs per kind. `-r <bfs_shell> <image>` replays one.
* `replay.sh <bfs_shell> <dirs...>`: replays every saved image with another
  build and counts "original kind|result".
* `regress.sh <stock> <fixed>`: runs the script on every seed with both
  builds and diffs the output (fixes must not change intact volumes).
* `hangbt.sh <bfs_shell> <images...>`: runs a hanging image under gdb and
  prints the backtrace after 25 s.
* `triage.sh`: one line per kind with its top frames.

    VM 101: SAN="-fsanitize=address,undefined -fno-sanitize=alignment -fno-omit-frame-pointer -g -O1"
    jam -q -sCCFLAGS="$SAN" -sC++FLAGS="$SAN" -sLINKFLAGS="-fsanitize=address,undefined" "<build>bfs_shell"

## Campaigns (VM 101, 2 workers)

| run | build | iterations | kinds | notes |
|-----|-------|-----------:|------:|-------|
| c1 | stock + B1 workaround | short | - | classifier shake-down |
| c2 | stock + B1 workaround | 2 x ~11000 | 24 | stopped: saturated |
| c3 | fixes A-E | 2 x ~2600 | 5 | stopped for fix2 |
| c4 | fixes A-F (fix2) | 2 x ~6000 | 3 | 2 HANG (checkfs), 1 fixed since |
| c5 | fixes A-H (fix4) | 2 x ~10000 | 2 | 2 HANG = G2; stopped for fix5 |
| c6 | fixes A-I + strict put_vnode (fix5) | 2 x ~2500 | 0 | stopped for fix6 |
| c7 | + G2, B1 (fix6) | 2 x ~3000 | 0 | stopped for fix7 |
| c8 | + super block check v2 (fix7) | 2 x ~1000 | 1 | finding J; stopped for fix8 |
| c9 | + B2 (fix8) | 2 x ~1000 | 2 | J again, finding K |
| c10 | + J (fix9) | 2 x ~1000 | 0 | stopped for fix10 |
| c11 | + K, all 13 branches (fix10) | 2 x ~31500 | 2 | findings L (HANG) and M (PANIC); stopped for fix12 |
| c12 | + L, M (fix12; fix13 adds N, KDEBUG-only) | 2 x 40000 | 1 | finding O (SIGNAL9: checkfs 5 GB) |
| c13 | + N, O (fix14) | 2 x 40000 | running: 0 kinds after 2 x 35500 | seeds 131, 132 |

Replaying all saved c1-c4 images with fix4: everything is clean except the
checkfs directory-cycle hangs (G2). `regress.sh stock fix4`: identical output
on all seeds; eight new mkbfs volumes (1K-8K blocks, 2 MB-20 GB) mount and
work with fix4.

## Findings

| id | where | what | fix |
|----|-------|------|-----|
| A | disk_super_block::IsValid | shifts by unchecked block/group shift (0x4000000b passed as 11, bitmap buffer then overrun), divide_roundup by 0 and overflow, log/root/index runs not checked (negative or past-last group -> block cache panic), log_end far past the log (FreeLogBlocks overflow), log overlapping the bitmap (journal writes over cached bitmap blocks, panic at unmount) | bfs-superblock-check |
| B | CachedBlock, CachedNode, Inode::Sync, ValidateBlockRun, bfs_inode::InitCheck, Trim | on-disk block numbers given to the block cache unchecked: "invalid block number" panic from get_vnode, UpdateNodeFromDisk, B+tree nodes, fsync, bitmap allocation; ValidateBlockRun/InitCheck allowed group == AllocationGroups() | bfs-block-range |
| C | bfs_inode::InitCheck, Inode::AllocatedSize | data stream sizes unchecked: NeedsTrimming round_up overflow, AllocatedSize overflow and division by zero (stat -> KDL) | bfs-allocated-size |
| D | bplustree_header::IsValid | RootNode() % NodeSize() before checking the node size (0 -> division by zero); MaximumSize() - NodeSize() in IsValidLink() overflowed for a maximum size near INT64_MIN (finding K, c9, same branch) | bfs-btree-node-size |
| E | bfs_inode::InitCheck | small_data sizes unchecked: _RemoveSmallData memmove/memset past the inode | bfs-inode-small-data |
| F | Index::SetTo | index entry pointing to a non-directory: query iterator on a NULL tree | bfs-index-tree |
| G | B+tree duplicates | fragment index up to 1023 (16 fit): iterator, insert, remove, check read/write past the node; count unchecked in the iterator; _FindInternal subtraction overflow | bfs-btree-duplicates |
| H | BPlusTree::_RemoveKey | key end past all_key_length: memmove of a negative (huge) size | bfs-btree-remove-key |
| I | FileSystemVisitor (checkfs) | root, indices, removed inodes and attribute directories pushed on the walker's stack after Vnode::Keep() without checking get_vnode(): popping then put_vnode()s a vnode never got -> "put_vnode(..): not found!" panic. fs_shell's put_vnode() only returns an error, so the fuzz build missed it; found by the kernel check (attribute run 8192 past the end, and 808 = a block that is no inode) | bfs-visitor-vnode-refs |
| G2 | FileSystemVisitor (checkfs) | a directory entry pointing back to an ancestor directory: checkfs loops forever (1.5 M nodes). Needs a visited-directory set; descending only from the stored parent would skip subtrees (and free their blocks in repair mode), so not that | bfs-visitor-dir-cycle (on top of bfs-visitor-vnode-refs) |
| B1 | BlockAllocator::CheckBlocks | while-condition reads fGroups[fNumGroups] (one past the array) on every mount of a single-group volume; benign read | bfs-checkblocks-bound |
| B2 | Inode::SetFileSize | a failed grow (ENOSPC) shrank the stream to its old size, freeing preallocated blocks of earlier transactions; the caller aborts, the bitmap comes back, used_blocks stays lowered (df shows too much free space until the next mount: "volume reports 4000 used blocks, correct is 4047"). Stock reproduces it on a fresh 4 MB volume (`b2.sh`) | bfs-grow-failure-count |
| J | bfs_get_vnode | an inode's own block_run (inode_num) never compared with its block: walkers push BlockRun() (put_vnode of a vnode never got -> panic), Free() of a deleted inode uses it (frees another node's block) | bfs-inode-self-run |
| L | B+tree walks | leaf (or duplicate) nodes linked in a cycle: TreeIterator::Traverse() never ends (`ls` of the directory printed the same entries forever, c11 i2050). Only _SeekDown() bounds its walk; Goto(), Find(), BPlusTree::Find() and Replace() only stop on a node linking to itself. Each walk now gives up after more nodes than the tree can hold (min(maximum size, stream size) / node size) | bfs-btree-walk-bound |
| M | InodeAllocator::New | the bitmap marks the root's block (514) free; the next file created gets it and new_vnode() panics "vnode 2:514 already exists" (the kernel VFS panics the same way, vfs.cpp new_vnode()). Now asks get_vnode_removed() first and fails with B_BAD_DATA (c11 i29776; stock panics too) | bfs-inode-alloc-in-use |
| N | BlockAllocator::_Initialize | reserved blocks (super block, bitmap, log) partly marked free: mount re-allocates the whole range from group 0. Under KDEBUG AllocationBlock::Allocate() panics "blocks already set!" (kernel round 3, both architectures, the c11 i29776 image); on any kernel the blocks already marked are counted twice and used_blocks is written from the count before the repair (stock: "volume reports 4692 used blocks, correct is 4693" in checkfs, `rr.sh`). Now allocates only the free runs, per allocation group, and fixes the free count. bfs_shell has no KDEBUG, so the fuzzer only saw the count | bfs-reserved-repair |
| O | TreeCheck (checkfs) | header declares 1073741825 levels: TreeCheck mallocs 8 bytes per level (8 GB, then initializes it: 5 GB RSS, 12-17 s, killed by the fuzzer as SIGNAL9, c12 i9337); on 32-bit sizeof(off_t) * levels wraps to 8 bytes and the init loop writes past the heap block. _ValidateChildren() recursion is bounded by the same number. Now at most 64 levels (a level is only added when the root is full; streams never shrink: < 64 levels for 2^53 nodes). fix14: 26 MB, 0.04 s. The same damaged count also bounded _SeekDown(); bfs-btree-walk-bound now caps it by _MaxNodes() as well (amended, 7d56b3426b) | bfs-treecheck-levels |
| - | CheckVisitor::_SetCheckBitmapAt | heap overflow (c2) | gone with A-H (replay clean) |

Haiku has the same code for all of these. No RenkuOS PR does BFS on-disk
validation (precedent: ext2 #905, exfat #906, btrfs #921); open BFS PRs: #964
(grow a volume), #994 (indices on a full disk) - no overlap.

## Branches (own worktree, from origin/main d2b9176d6e, local only)

The first thirteen merge together without conflicts (bfs-all 9c59b238e5; with L and M: bfs-all15 c5252fa343; with N: bfs-all16 79f5cc6688, all without conflicts); bfs-visitor-dir-cycle is
based on bfs-visitor-vnode-refs (both change Start() and the attribute
directory push), the others on main. Patches (format-patch, with
the commit message) are in `patches/`.

| branch | files | +/- |
|--------|-------|-----|
| bfs-superblock-check | Volume.cpp | +61 -1 |
| bfs-block-range | Volume.h, Volume.cpp, CachedBlock.h, BPlusTree.cpp, Inode.cpp, BlockAllocator.cpp | +59 -11 |
| bfs-allocated-size | Inode.cpp | +22 |
| bfs-btree-node-size | BPlusTree.cpp | +6 |
| bfs-inode-small-data | Inode.cpp | +11 |
| bfs-index-tree | Index.cpp | +6 |
| bfs-btree-duplicates | BPlusTree.cpp | +48 -7 |
| bfs-btree-remove-key | BPlusTree.cpp | +1 |
| bfs-visitor-vnode-refs | FileSystemVisitor.cpp | +23 -10 |
| bfs-visitor-dir-cycle | FileSystemVisitor.cpp, .h | +78 -3 |
| bfs-checkblocks-bound | BlockAllocator.cpp | +3 -1 |
| bfs-grow-failure-count | Inode.cpp | +12 -3 |
| bfs-inode-self-run | Inode.cpp, kernel_interface.cpp | +15 |
| bfs-btree-walk-bound | BPlusTree.cpp, .h | +37 -6 |
| bfs-inode-alloc-in-use | Inode.cpp | +11 |
| bfs-reserved-repair | BlockAllocator.cpp | +39 -1 |
| bfs-treecheck-levels | BPlusTree.cpp | +18 -4 |

## Kernel check (kernel/)

`kernel/kt.sh <image>`: copy a saved crash image, `diskimage register`,
`mount -t bfs`, the fuzz script's operations with real tools (ls -lR,
listattr, cat, query -v, checkfs -c, mkdir, cp, touch, ln -s, mv, rm, rm -r,
mkindex -d, sync), unmount, unregister. The bfs add-on is built from main
(d2b9176d6e) and from main + all fixes in the VM's shared tree (its bfs dir
replaced only during jam, restored after: `build.sh`, `build109.sh`), and the
fixed one installed in a repacked haiku package (revision 132). Everything
under Proxmox snapshot bfsfz-claude, rolled back and deleted at the end.
KDL text only shows with vga=std (virtio shows a frozen desktop); the scripts
set it for the run and the rollback restores the config.

VM 108 (x86_64, RenkuOS nightly built 2026-12-06, `uname` hrev60072+2027,
package revision 1):

* stock bfs, 3 images (one per boot, rollback after each): all 3 hang the
  VM; screens: `108-stock-AllocatedSize-divide.jpg` (Divide Error in
  Inode::AllocatedSize from `ls`, fix C), `108-stock-get_vnode-invalid-block.jpg`
  (get_cached_block: invalid block number 8192 (max 8191) from bfs_get_vnode in
  checkfs, fix B); the third (s11-i177) hung at `query`.
* main + fixes A-H, all 88 saved c2/c3 images: found finding I
  (`108-fixed8-checkfs-put_vnode.jpg`), fixed, rebuilt.
* main + fixes A-I, 88 images: 82 without any KDL; 2 hit a Divide Error in
  `bfs715`, an old unfixed BFS build in ~/config/non-packaged (from the #994
  evidence) whose identify runs on every registered disk
  (`108-bfs715-identify-divide.jpg`: the fix A bug without mounting);
  rerun with the 45 old BFS test add-ons moved aside: refused at mount, no
  KDL; 4 entered KDL through BFS's own Volume::Panic() ("BFS panics!",
  `108-fixed9-BFS-panics-ValidateBlockRun.jpg`): ValidateBlockRun() from
  Inode::FindBlockRun() reading a B+tree header (2), TreeIterator::Traverse()
  in a query (2). Volume::Panic() switches the volume to read-only and calls
  kernel_debugger() only #if KDEBUG (nightlies are), so `continue` goes on;
  release builds do not stop. Whether a damaged disk should stop a KDEBUG
  kernel at all is a policy question for the user, not changed here.

VM 109 (x86_gcc2 primary, same nightly build id, package revision 1), same
scripts (`kstock109.sh`, `kfixed109.sh`; the 29 old BFS test add-ons in
non-packaged moved aside before the fixed run):

* stock bfs, 3 images: all 3 KDL. `109-stock-AllocatedSize-divdi3.jpg`
  (Divide Error in __divdi3 from Inode::AllocatedSize, `ls`),
  `109-stock-get_vnode-invalid-block.jpg` (invalid block number 8192 (max
  8191), checkfs), s11-i177: "BFS panics!" in `query`.
* main + fixes A-I, 88 images: 84 without any KDL, the same 4 as on VM 108
  stop in BFS's own Volume::Panic() ("BFS panics!", checkfs 2, query 2).

Both architectures agree: every hard panic from the fuzz images is gone; the
only KDL left is BFS's deliberate KDEBUG trap on detected damage.

## Kernel check round 2 (bfs-all 9c59b238e5, 13 branches)

VM 108 (x86_64), `kr2.sh 108`: snapshot, haiku package rev 132 with the fixed
bfs (34a8fa14), cold start vga=std, the 45 old BFS test add-ons moved aside,
then:

* `kmkfs.sh`: `mkfs -t bfs` on 64 MB images, block sizes 1024-8192, with and
  without noindex; mount, copy, mkdir, mkindex, query, checkfs -c, unmount,
  remount, compare: 8 of 8 "remount ok" with the fixed bfs (and 8 of 8 on
  stock). The first try failed 8 of 8 on both because of the script: mkfs asks
  twice and wants "yes", and Tracker keeps a new volume busy for a moment
  (unmount now retries).
* 96 crash images (c2-c9): 91 without KDL; 5 stop in BFS's own
  Volume::Panic() ("BFS panics!", checkfs 2, query 3), the KDEBUG trap on
  detected damage, as in round 1. No other KDL.

VM 109 (x86_gcc2), `kr2.sh 109`: the same: mkfs 8 of 8, and the same 5 images
stop in "BFS panics!" (checkfs 2, query 3), no other KDL.

## Kernel check round 3 (bfs-all15, 15 branches)

98 images (96 + the two c11 ones), `kr3.sh`, VM 109 and VM 108: mkfs 8 of 8 on
both; the c11 hang image (L) is clean; the c11 i29776 image (M) now panics
at mount: "blocks already set!" (finding N, `108-r3-blocks-already-set.jpg`);
the other 5 stops are the same "BFS panics!" as before.

## Kernel check rounds 4 and 5

Round 4 (bfs-all16, adds N), 99 images (+ `rr/reserved-3-7-9.img`: seed1k with
the bitmap bits of reserved blocks 3-7 and 9 cleared), `kr4.sh`; round 5
(bfs-all17 97b1f3adb2, adds O and the _SeekDown bound), 100 images (+ the c12
image), `kr5.sh`. Both on VM 108 (x86_64) and VM 109 (x86_gcc2):

* mkfs 8 of 8 on both, every round;
* the c11 i29776 image (M, then N in round 3) mounts and finishes: no
  "blocks already set!" any more; the rr image mounts (repair) without KDL;
* round 5: the c12 image (O) finishes;
* the only stops left are the same 5 "BFS panics!" (Volume::Panic() under
  KDEBUG: checkfs 2, query 3) as in every round.

bfs-all17's bfs directory is the code fix15 runs on VM 101 (one comment line
apart).

## fix5 and fix6 (VM 101)

* fix5 (A-I + strict put_vnode): replay of all 105 saved c1-c5 images: no
  crash anywhere; of the 10 saved HANG images 5 now end, 5 (G2 directory
  cycles in checkfs) still hang.
* fix6 (fix5 + bfs-visitor-dir-cycle, `build6.sh`): the 5 G2 images end in
  under a second, FATAL "directory .. has another entry .. not visiting it
  again"; all 4 seeds clean; replay of all 105 images: no crash, no hang.

## Regression found and fixed in bfs-superblock-check (fix7)

The first version of the super block check broke volume creation: every
`bfs_shell --initialize` (all block sizes, 4 MB to 400 GB, with and without
noindex) failed with -1 on fix1-fix6, because Volume::Initialize() checks its
super block before the root and index directories exist, and the new check
wanted both runs after the log. It also wanted log_start/log_end <= log
length, but the journal takes them modulo the log size and Initialize() stores
the log's first block there; and it rejected volumes made with "noindex"
(zero index run). Nothing earlier initialized a volume: the seeds were made
with an older build, the kernel check only mounted images. Found while
reproducing B2.

Fixed (amended commit 149fb2cdd8): zero root/index runs are accepted, and
log_start/log_end must be 0..end of the log (block number). `build7.sh`: the
initialize matrix (7 sizes x indices/noindex: init, cp, mkdir, query,
remount + checkfs) passes with stock and fix7, fails everywhere with fix6.
`check7.sh`: stock-made volumes (with and without indices) on fix7, regress
on the seeds, replay of every saved image with fix7.

Lesson for every BFS change: test initialize (mkbfs / DriveSetup, with and
without noindex) and big volumes, not only mount.

## Soak (kernel/soak/, bfs-all17 as the boot volume's file system)

VM 108 (x86_64), `ksoak.sh`, `ksoak2.sh`:

* stress-ng, every filesystem stressor plus aio, readahead, revio, seek, 2
  instances, 30 s, --verify, on /boot/home: stock and fixed give the same
  results: 31 pass, 17 do not apply on Haiku (passed: 0), 0 fail.
* filerace and revio hang stock and fixed alike; neither is in bfs
  (perf-scaling, perf-audit/results/stall-filerace-revio/): filerace is a KDL
  (NULL fCache in PageWriteTransfer::Schedule() from fsync, fixed by #996,
  newer than the 2026-12-06 nightly on the VMs; my screenshot showed the
  desktop only because that boot was not on vga=std), revio a page writer
  livelock (IsOverQuota(), "vnode N is busy!"; air/OS #146). The soak runs
  them last.
* 10 min concurrent mix (hdd, dir, dentry, rename, link, symlink, xattr,
  metamix, filename, iomix; 2 each): 16 passed, 0 failed.
* Crash test: 4 Proxmox hard resets during stress-ng writes with `sync`
  every 3 s, on stock and then on fixed; each boot replays the journal
  (807-1876 files survive), then checkfs -c /boot: 0 blocks not allocated,
  0 blocks already set, no error lines, every time, on both. "Blocks could
  be freed" grows by about 80000-190000 per crash on both (preallocations
  of open files; stock behaviour). A first crash run without the syncs lost
  every write before the reset (nothing to replay), so it proved nothing.

VM 109 (x86_gcc2), `ksoak3.sh`: the same. Stressors: 30 pass on stock and fixed,
the same 17 do not apply, 0 fail; revio and filerace hang both (as above).
Mix 16 passed, 0 failed. Crash test with syncs, 4 resets on stock then 4 on
fixed (888-2076 files survive): 0 blocks not allocated, 0 already set, no
error lines after any of them. Two checkfs runs on the live volume show one
"could not be opened" line: "Renku" on stock before any test (the disk as it
is), and "abstract" once after the fixed stressors, gone in the next check
(an entry removed while checkfs ran).

## Decision: Volume::Panic() stays

The user decided (2026-12-14) to leave BFS's Volume::Panic() KDEBUG trap
("BFS panics!" on detected damage, kernel_debugger only under KDEBUG) as it
is. The PRs mention it: the 5 images that still stop a nightly kernel stop
there, by design, not in a crash.

## Still to do before any PR

* heavy BFS stress/soak on both (memory: BFS patches need crash, concurrency
  and soak testing), boot from a BFS volume with the fixes;
* completeness review and REVIEW.md per branch, recorded in STATUS;
