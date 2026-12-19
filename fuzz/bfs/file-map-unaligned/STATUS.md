# X: bfs_get_file_map() maps a file beyond its last block (data loss)

Branch bfs-file-map-unaligned c5f16dd841 on d2b9176d6e, local, not submitted.
Independent of V/W (double-indirect-shrink), found while testing them.

Cause: the last extent's length is round_up(Size() - offset), right only for
a block aligned offset. FileMap drops everything after an unaligned new size
and continues from there. The extent then covers (offset % block size) bytes
of a block the file does not own.
Effect: the start of the next block is written to the wrong place. Wrong only
after a remount; checkfs reports no errors. It can overwrite another file.

## Tests (sstress.sh, 6 files, append/cut/fsync, 10000 ops per cycle; V+W in both)
| | without X | with X |
|---|---|---|
| x86_64 VM 108, 2 KiB blocks | 1210 bytes bad at cycle 3, same in 2 runs | 30 cycles, 0 bad |
| x86 gcc2 VM 109, 1 KiB blocks | 293 bytes bad at cycle 11, same in 2 runs | 30 cycles, 0 bad |
VM 109 also ran kernel patch T, VM 108 the stock kernel.
bfs_shell fix19 (all fixes): regress, replays, init matrix OK on VM 101.

Soak with V+W+X on VM 109, new seeds: 60 cycles each at 1, 2 and 4 KiB blocks,
60 with small files: 240 of 240 clean. X alone, small files, 2 KiB: 60 of 60.
"General system error" page write messages also appear with X (20 of the 240
cycles), so they are a separate matter. By reading: PageWriteTransfer::
SetStatus() fails a whole transfer that a concurrent cut made shorter.

Unmodified nightly (hrev60072+2732) on VM 108: cycles 1-2 clean, then bug V in
cycle 3: "Bad data" write failures, panic "node wasn't used!" in unmount
(logs/ss108nightly.txt). So X was not shown on its own on a nightly.

## Open
- 2 of 5 lost ranges (f1 7 bytes, f3 896) do not match their own file's
  history; overwritten by another file is a guess. Both are gone with X.
- Real disk and crash tests (running with the double indirect port).
- REVIEW.md check, PR draft.

Searched 2026-12-15: no RenkuOS PR found; same line in RenkuOS main and Haiku
master, in air/OS master and in both R5OS copies (haiku/, distro/kernel/): not
fixed in any of them.

## On the unmodified nightly (VM 109, x86 gcc2, hrev60072+2732, 2026-12-15)
sstress with SS_MAX=1500000 (files never reach the double indirect range, so
the other bug is not involved), 1 KiB blocks: 23 cycles clean, then 455 bytes
wrong at the start of one block of f4 after the remount, checkfs clean
(logs/nightlysmall.txt). The same seeds ran 60 cycles clean with V+W+X and
kernel patch T. Pure comparison (nightly against nightly + X only) queued.
The wrong bytes are other data; f4 was 459, not 455 bytes past a block when it
last grew past that block, so where they came from is not explained.
"General system error" page write messages: also on the nightly (cycle 5, 2
messages), so not from our patches.
Pure comparison done (same nightly kernel 5106ec28, same seeds): nightly loses
the same 455 bytes at cycle 24 in 3 of 3 runs; with only X (bfs 516211a2) 2 of
2 runs of 60 cycles are clean. logs/pure-*.txt.

## Real hardware, laptop (x86_64, USB Seagate disk), 2026-12-18 (t134)
Found while testing #1666 on the laptop: shrinkstress (6 files, 4000 ops, seeds BS+cycle) straight on the USB disk, unmount, remount,
verify, 10 cycles x block sizes 4096/1024/2048 (direct132.sh).
- stock 2732 (kernel d4292f36, bfs e4be21fa): 7 of 30 cycles with bad bytes (in ../image-io-deadlock/laptop-direct-stock-2026-12-18.txt).
- main 76688df9fd kernel 17bbcf27 + bfs 83642875: the same 7 cycles, the same first bad offsets (352256, 569344, 49152, 188416, 32768,
  194560, 817152) and almost the same counts. evidence/laptop-direct-main-2026-12-18.txt
- main kernel 17bbcf27 + bfs with #1492 (8bf405ae5b applied to 76688df9fd, 4dd6e770): 0 of 30, every byte right.
  evidence/laptop-direct-1492-2026-12-18.txt
Built on the VBox VM in an own clone; the packages carry the main kernel because a main-built bfs needs symbols the 2732 kernel lacks
(symcheck.sh gate before any install). md5 of kernel and bfs proven after each restart. Stock restored after (d4292f36 / e4be21fa /
haiku package 024ecd19 / devel back).
