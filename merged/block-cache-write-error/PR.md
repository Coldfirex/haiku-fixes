Title: block_cache: don't report a stale errno after a short read or write

Target: RenkuOS/Source `main`. Three commits: one import from Haiku, its
ledger row, and the fix.

## What is wrong

When a device fails in the middle of a request, `read_pos()` and
`writev_pos()` return the number of bytes transferred, not -1, and leave
`errno` alone. The block cache still used `errno` in that case:

- the write-back log line printed whatever `errno` held from before.
  With I/O errors injected through QEMU, a failed one-block write-back
  was logged as "could not write back 1 blocks (start block 1): No error";
- a short read in `get_cached_block()` returned that old `errno` as its
  error code, when it was not 0, so the caller got the code of some
  earlier, unrelated failure.

The kernel builds libroot's `uio.c`, so on a real failure these calls
return -1 and set `errno`, as in userland. That case already worked and
stays as it is.

## The change

- `block_cache: Fixed build with block/debug tracing turned on` (Haiku
  `38f6c0f8d1`, Axel Dörfler, imported with `git cherry-pick -x`):
  without it, turning on the block cache's tracing breaks the build. I
  used the tracing while working on this. Ledger row in `UPSTREAM.md`.
- `block_cache: don't report a stale errno after a short read or write`:
  a small helper, `transfer_error()`, returns `errno` when the call
  returned -1 and `B_IO_ERROR` after a short transfer. Both transfer
  sites use it: the write-back in `BlockWriter::_WriteBlocks()` and the
  read in `get_cached_block()`.

What the block cache does with a failed transfer is unchanged: the
write-back still counts as failed, and the read still fails. Only the
reported error code and log text change.

## Revert plan

Revert `bcc4250bb7`; `965fbec1db` and `3576700482` can follow if
wanted (the import only touches tracing code, which is compiled out by
default). Nothing else depends on these commits. After a revert, the
log says "No error" again for a short write.

## How this was tested

Test kernels built from `main` 76688df9fd plus these commits; after
#1592 (which changed the same read path) was merged, the branch was
rebased onto it and the x86_64 VM test below was run again on the
combined code, with the same result.

- Proxmox/QEMU VMs with an emulated NVMe test drive (256 MiB, BFS), I/O
  errors injected with QEMU blkdebug on the bitmap and root inode
  blocks, so that BFS's write-backs fail. The same test on the stock
  kernel and with the fix:

  | Log line | stock | fixed |
  |---|---|---|
  | could not write back 1 blocks (start block 1 / 2057) | No error | I/O error |
  | could not write back 2 blocks (start block 1 / 2057) | I/O error | I/O error |

  - x86_64 (VM 108): as in the table.
  - 32-bit x86 (`x86_gcc2h`, VM 110): as in the table.

  On both, the volume behaved as before: it went read-only, `fsync()`
  after the failure returned an I/O error, it unmounted, and the next
  boot replayed it cleanly (`checkfs`: 0 blocks not allocated, 0 already
  set).
- Builds: x86_64 and 32-bit x86 kernels, the userlandfs Haiku kernel
  emulation library (which also builds `block_cache.cpp`), all with 0
  warnings in `block_cache.cpp`.
- With block and debug tracing turned on (`ENABLE_TRACING`,
  `BLOCK_CACHE_BLOCK_TRACING`): the build stopped with four errors
  without the import. With it, one older error is left:
  `uint32 size = LONG_MAX;` in `dump_block_data()`, which Haiku master
  has too.
- Real hardware: Dell XPS 15 9560 laptop (x86_64), BFS on a Seagate
  Backup Plus Slim USB hard disk (whole disk, 2 KiB blocks, fresh
  `mkfs`). Stock build 3365 with only the kernel replaced (`main`
  76688df9fd is build 3365, so the kernel differs from stock by this
  change alone). stress-ng 0.21.04 filerace, dir, rename, dentry and
  metamix, 2 instances, 2 x 60 s each, with an unmount, mount and
  `checkfs -c` after each run: 10 of 10 runs completed with 0 failures,
  `checkfs` exit 0 and 0 blocks not allocated / already set / could be
  freed every time, no panics.

## Known limits

- The short-read case of `get_cached_block()` was not hit in these tests
  (the injected read errors returned -1). Its handling is the same as on
  the write side.
- `src/tools/fs_shell/block_cache.cpp`, the host-tool copy, is left
  alone: there `FATAL()` is `fssh_panic()`, which stops the tool on any
  failed block read, so its error return after the read is never used.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
