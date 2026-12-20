<!-- READY 2026-12-20: branch dma-transfer-size-partial faf78110b9 on main fbc6824e22; rows: t207-t209 (without), t210, t211/t211b, t212. -->
kernel/device_manager: count the partial begin against the transfer size

`DMAResource::TranslateNext()` can build a DMA vec that is longer than the memory it describes. With an AHCI disk it was 64 KiB over a 4 KiB page: a write then sends 60 KiB of unrelated memory to the disk after the request, and a read would let the controller write over it. With assertions on, it ends in

```
PANIC: ASSERT FAILED (dma_resources.cpp:656): dmaVec.base >= dmaBuffer->PhysicalBounceBufferAddress() && ...
```

in the disk's I/O scheduler thread.

Why: when a request does not start on a block boundary, the start goes through the bounce buffer: a whole block for a write, the partial bytes rounded to the alignment for a read. That block counts in `dmaLength`, but `totalLength` was capped at `max_transfer_size` without it. So `dmaLength` reaches the limit while a few bytes of the data are still left, and the transfer-size cut makes the next vec 0 bytes long. `_RestrictBoundaryAndSegmentSize()` computes `base + (length - 1)`, which for a 0 length on a boundary wraps below it, and the length becomes the distance to the next boundary: 64 KiB for AHCI. Off a boundary the length stays 0, and the vec is bounced whole, past the transfer limit.

A trace on a 32-bit system with an AHCI disk (where `max_transfer_size` is 255 blocks) caught it in one line, right before the panic (shortened):

```
TRACE: vec 27 base 0x2f450000 maxLength 0x1f3 transferLeft 0x1f3 dmaLength 0x1fe00 max_transfer 0x1fe00 length 0x0 -> 0x10000
```

`0x1f3` is the request's partial begin (499 bytes). The 0 length happened 26 times in 10 minutes under the test below.

Now the partial begin is taken off the transfer-size cap, as the `maxOperationLength` cap right after it already does, and the loop stops should the cut still leave 0. The rest of the request goes to the next operation, as it does when the limit is reached exactly.

## Found by / Standard / Other systems

- **Found by:** a write, fsync and truncate test on a 32-bit VM, which panicked in the disk I/O thread with and without an unrelated change under test; a trace of the vecs at the assertion showed the 64 KiB vec.
- **Standard:** none; the controller's limits (AHCI: a scatter/gather entry must not cross 64 KiB) are what the DMA restrictions describe.
- **Other systems:** Haiku has the same code (`haiku/haiku` master, unchanged lines); so do the Haiku forks air/OS and R5OS. In Linux the block layer splits a request to the queue limits (`max_sectors`, `max_segment_size`, `seg_boundary_mask`) before it maps it to a scatter/gather list.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. The over-long vec and the panic come back for unaligned requests that reach the transfer limit.

## How this was tested

The test: 4 files at once, each with a thread writing 64 KiB blocks with `pwrite()` + `fsync()`, one doing `msync()` on a mapping and one truncating and growing the file again, on a fresh BFS volume on an AHCI disk (4 GiB, SATA on the VM host), 10 minutes per run; `checkfs` after each run; a serial log on the host. Kernels from main 76688df9fd without and with this commit (the file is the same on fbc6824e22), BFS from the same tree; loaded md5s checked after each restart.

| | without the change | with the change |
|---|---|---|
| x86 gcc2 VM, 10 min per run | main: both 10-minute runs panicked, after 40 s ("no more requests for owner", Haiku #14869) and after 6 min (this assertion); main + the trace below: 2 of 3 runs panicked with this assertion | 3 runs (one of them with the trace below), no panic, `checkfs` 0 after each |
| x86 gcc2 VM, with a trace of 0-length cuts and over-long vecs | 26 zero-length cuts in 10 min; in the next run the 64 KiB vec and the panic | 0 lines in 10 min, no panic, `checkfs` 0 |
| x86_64 VM, the test, `stress-ng --iomix 2` and `stress-ng --hdd 2 --hdd-opts fsync` | (no panic seen before either) | no panic, `checkfs` 0 after each (iomix was stopped by the OOM killer after 7 min: that kernel leaks page tables, fixed separately in #1756) |
| Laptop (x86_64), USB disk: the test, then `stress-ng --hdd 2 --hdd-opts fsync`, 5 min each, this commit on main fbc6824e22 | | no panic, `checkfs` 0 after each |

VMs: stock 2732 with the test kernel. Laptop: Dell XPS 15 9560, USB disk Seagate BUP Slim 2 TB, stock build 3092 with the test kernel; its USB disk has other DMA limits, so this row only checks that nothing else breaks.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
