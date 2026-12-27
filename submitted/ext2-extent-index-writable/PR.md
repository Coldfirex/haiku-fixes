Writing a very fragmented file on an ext4 volume could panic the kernel: `ExtentStream::Enlarge()` changed a block that it had opened read-only. In a second case it wrote before the start of an array on the stack.

## What is wrong

The extents of a file are stored in a tree. When the last leaf is full, `Enlarge()` looks for an index block with a free entry and adds a new leaf there.

- **Read-only block:** the index block is opened with `CachedBlock::SetTo()`, but then an entry is added to it. If the block was not changed in the same transaction before, the assert `block->CanBeWritten()` in the block cache panics. Without that assert, the new entry could be lost.
- **Wrong place in the path:** `path[]` has the blocks from the root down to the leaf. A new index block was stored at the level above its own. If only the root has a free entry, `level` is -1, so `path[-1]` was read as the hint for the allocation, and then overwritten.

With 1 KB blocks, the first case needs a file with more than 336 extents, and the second one more than 7056. With 4 KB blocks, the numbers are 1360 and 115600.

## What changes

The index block is made writable before it is changed, and the new block is stored at its own level. There is no measurable cost expected: one more lookup in the block cache each time a leaf is added. This was not measured.

## Revert plan

Revert the commit. Nothing on disk changes, and nothing else depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs only so far, on file system images; the hardware and stress runs are still open.

The tested build had this change and seven other independent ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. One of the others is #2334: without it, these files cannot be read after the volume is mounted again if it has metadata checksums. The checksums of the loaded files were compared with the build before each run.

The test lets two files grow in turn by 1 KB each on a volume with 1 KB blocks, so that every block is an extent of its own. With 8000 blocks for each file, both cases above are reached. The unfixed systems panicked in the test with 1500 blocks: hrev60072+4281 on x86_64, and `main` (7be645aa65) on x86_gcc2h.

| Right blocks after mounting again | Unfixed | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| 2 files of 1500 blocks | panic | 3000 of 3000 | 3000 of 3000 |
| 2 files of 8000 blocks | not reached | 16000 of 16000 | 16000 of 16000 |

`e2fsck -fn` found no errors in the images after this, neither with the files nor after they were removed.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm

