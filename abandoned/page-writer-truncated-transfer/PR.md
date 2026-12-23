<!-- READY 2026-12-20: branch page-writer-truncated-transfer-r1 4e85a533b4 on main fbc6824e22; all rows filled (t197, t203, t205, t206, t207). -->
kernel/vm: a write cut short by a truncate is not a failed write

When a file is truncated while the page writer is writing its pages, the kernel logs every page of that write as failed and writes it again, although the disk is fine:

```
KERN: PageWriteWrapper: Failed to write page 0xffffffff8343c1c0: General system error
```

A test that writes, fsyncs and truncates a few files in parallel gets about 3000 of these lines a minute on a healthy disk (on a laptop with a USB disk and on a VM). Each one also puts the page back into the modified queue, so it is written again for nothing.

Why: `PageWriteTransfer::SetStatus()` fails the whole transfer when fewer bytes were written than its pages hold. When the file shrinks during the write, BFS stops at the new end (`file_map_translate()` has nothing past it), so the transfer comes back short with `B_OK`. `VMCache::Resize()` has already taken the pages beyond the new end away from the writer; the pages before the cut were written, but are reported as failed.

Now a short transfer also succeeds when it reached the cache's current end: `Resize()` frees the pages past the new end before it sets `virtual_end`, and BFS resizes the file cache before the file map, so a write cut by the map always sees the new end. `virtual_end` is read without the cache lock here; a stale, larger value only fails the transfer as before. A real short write of pages that are still in the cache (a failing disk, swap) fails as before too.

This is the `SetStatus()` part of AirOS 2771f1d3ef by jmgasper (MIT); its other two parts are already in RenkuOS as #322 and #996.

## Found by / Standard / Other systems

- **Found by:** hunting a laptop hang under fsync and truncate loads on a USB disk: about 10000 of these lines on a disk with no errors. They turned out not to be the cause of the hang, but they are wrong, and they hide real write errors.
- **Standard:** POSIX `ftruncate()` discards the data past the new size; a write of that data is not owed.
- **Other systems:** Haiku has the same code as RenkuOS. AirOS fixed it in 2771f1d3ef (where the same short transfer also made `fsync()` fail; in RenkuOS the synchronous path ignores the status).

- **Merge note:** #1774 changes the same lines in `PageWriteTransfer::SetStatus()` and sets `B_PARTIAL_WRITE` instead of `B_ERROR`. Whichever of the two merges second keeps both: this condition on `virtual_end` and `B_PARTIAL_WRITE` as the status. With `B_ERROR`, #1779 would make `fsync()` fail on a healthy disk in the cut-and-grown-again case. I will rebase the second one to that.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. The bogus "Failed to write page" lines and the extra writes come back.

## How this was tested

A test that runs, for 4 files at once, a thread writing 64 KiB blocks with `pwrite()` + `fsync()`, one doing `msync()` on a mapping, and one truncating and growing the file again, on a fresh BFS volume; "Failed to write page" lines counted from the syslog. Kernel from main 76688df9fd without and with this commit, BFS from the same tree; loaded md5s checked after each restart.

| | without the change | with the change |
|---|---|---|
| Laptop, USB disk, 5 min | 12411 lines (9550 pages), `checkfs` 0 | 0 lines, `checkfs` 0 |
| Laptop: the test, then `stress-ng --iomix 2`, then `stress-ng --hdd 2 --hdd-opts fsync`, 5 min each | | 0 lines in each, `checkfs` 0 each |
| x86_64 VM, 5 min (without) / 15 min (with) | 15709 lines (11413 pages), `checkfs` 0 | 31 lines, all in the same second (see below), `checkfs` 0 |
| x86_64 VM: `stress-ng --hdd 2 --hdd-opts fsync`, 15 min | | 0 lines, `checkfs` 0 |
| Laptop, this commit rebased on main fbc6824e22: the test, then `stress-ng --hdd 2 --hdd-opts fsync`, 5 min each | | 0 lines in each, `checkfs` 0 each |
| x86 gcc2 VM, 10 min each, twice (and once more before) | 22537 lines in 4 min (capped); then both 10-minute runs ended in a kernel panic in the disk driver's I/O thread, after 40 s and after 6 min (see below) | 38 and 33 lines (the same case as the 31 below), `checkfs` 0 both times; the earlier run ended in the `dma_resources.cpp` panic after 3 min |

The 31 lines on the x86_64 VM came from one write at one moment, in 15 minutes with about 313000 truncates: the case the change leaves alone on purpose, most likely a file grown again after the truncate before the transfer was checked, so the stale end fails it as before. The test's own "write failed" counts (a `pwrite()` cut short by the truncate) are the same with and without the change, about 0.2 % of the writes.

The x86 gcc2 VM (AHCI disk) panics under this test with and without this change, in the I/O scheduler thread: once with "no more requests for owner" (Haiku ticket #14869, still open) and twice with `ASSERT FAILED (dma_resources.cpp:656)`, the partial-end-write check of `DMAResource::TranslateNext()` (once without this change, once with it). This change does not alter any I/O request, only how a finished one is counted; those panics are separate bugs in the 32-bit I/O path, with their own fixes: the `dma_resources.cpp` assertion in #1758, "no more requests for owner" in #1768. The x86_64 VM and the laptop did not show them.

Laptop: Dell XPS 15 9560 (x86_64), USB disk Seagate BUP Slim 2 TB, stock build 3092 with the test kernel; its "without" kernel also had #1592, which only changes how the block cache ends a failed read (there were none). VMs: stock 2732 with the test kernel; a serial log was kept on the VM host (no panic on the x86_64 VM; the 32-bit panics are described above).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

