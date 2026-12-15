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

Unmodified nightly (hrev60072+2732) on VM 108: cycles 1-2 clean, then bug V in
cycle 3: "Bad data" write failures, panic "node wasn't used!" in unmount
(logs/ss108nightly.txt). So X was not shown on its own on a nightly.

## Open
- 2 of 5 lost ranges (f1 7 bytes, f3 896) do not match their own file's
  history; overwritten by another file is a guess. Both are gone with X.
- Branch with only X, tested alone; soak with other seeds; real disk; crash.
- "PageWriteWrapper ... General system error" seen with SS_MAX runs before X;
  not rerun with X.
- REVIEW.md check, PR draft.

Searched 2026-12-15: no RenkuOS PR found; same line in RenkuOS main and Haiku
master, in air/OS master and in both R5OS copies (haiku/, distro/kernel/): not
fixed in any of them.
