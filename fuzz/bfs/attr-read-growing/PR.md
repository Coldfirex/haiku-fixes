<!-- DRAFT, NOT READY: checkfs during attribute growth with #1511 underneath (laptop t141), final read. x86 gcc2 done. Branch bfs-attr-read-gap 9f119f01a2 on
#1658 (bfs-read-growing-write-main 0b0a53a002, main 76688df9fd). Post after #1658 merges (rebase onto main then), or stacked with a note. -->
bfs: let attribute reads wait for a write that grows the attribute

**Depends on #1658** (it uses `Inode::ReadFileAt()` from there; only the last commit is new here).

A large attribute is kept in an attribute file of its own. `WriteAttribute()` grows it through `Inode::WriteAt()`, which raises the size and allocates the new blocks before the data is in the file cache. `Inode::ReadAttribute()` read the attribute file with `ReadAt()`, so an `fs_read_attr()` in between read those blocks from the disk. It returned the attribute's previous contents, or the data of a deleted file. This is the attribute half that #1658's "Known limits" left open.

`ReadAttribute()` now reads with `ReadFileAt()`, which takes the gap lock shared, as `read()` does after #1658. An attribute file only grows inside a transaction that is already running (`WriteAttribute()`, or `_MakeSpaceForSmallData()` moving an attribute out of the small_data section). So its gap lock is only held exclusively by the thread that owns the journal, and readers that are in a transaction themselves (`checkfs`'s `CheckVisitor`) can still take it.

## Found by / Standard / Other systems

- **Found by:** `atg` (below), written for the gap #1658 names: on the nightly, about 1 in 250 reads of a growing attribute returned wrong data.
- **Standard:** attributes aren't in POSIX; the closest is XSH 2.9.7 for `read()`/`write()` (a read sees all of a write or none). Returning another file's old data is a leak either way.
- **Other systems:** Linux ext4 reads an xattr under `xattr_sem` shared (`ext4_xattr_get()`) and writes it with the same semaphore held exclusively (`ext4_write_lock_xattr()`), so a reader never sees a value being written. Haiku and r5os read the attribute file with `ReadAt()` and have no gap lock. AirOS (airos-works/haiku) has the gap lock but `ReadAttribute()` still uses `ReadAt()`.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. Reads of a growing attribute can then return old data again.

## How this was tested

Kernel and BFS built from main 76688df9fd with #1658, with and without this commit; the md5 of the loaded kernel and BFS add-on was checked after each restart.

`atg`: 1 GiB of 0x02 written to a fresh volume and deleted; then rounds of: remove the attribute, write it in 64 KiB `fs_write_attr()` calls up to 32 MiB, one byte value per round (0xaa / 0x55). 3 threads read 64 KiB near the end (from `fs_stat_attr()`); a read is wrong if it holds any other byte while the round is unchanged. 3 x 60 s.
- **Laptop** (x86_64, real hardware, USB disk), nightly hrev60072+3092 kernel with BFS from main: 1721 / 2090 / 1549 wrong reads (previous attribute and 0x02).
  - main + #1658: 1565 / 1772 / 1818 wrong reads.
  - main + #1658 + this: 0 / 0 / 0 of about 430000 reads each; more growth rounds than before (309-332 against 260-282).
- **x86_64 VM:** main + #1658: 4416 / 4197 / 5601; with this: 0 / 0 / 0 of about 210000 reads each.
- **x86 gcc2 VM:** main + #1658: 7182 / 7509 / 8605; with this: 0 / 0 / 0 of about 188000 reads each.
- **checkfs while attributes grow** (laptop, `checkfs -c` in a loop on the volume during 120 s of `atg`; `CheckVisitor` reads attributes inside its transaction, so this checks that the shared gap lock can't deadlock with it). Both builds with #1511 underneath, which fixes a checkfs panic this load hits otherwise: main + #1658: 272 runs, 254 wrong reads; with this: 269 runs, 0 wrong reads of about 2070000. No run hung (300 s limit), every one exited 0.
- **Soak:** `stress-ng --class filesystem --seq 0 -t 15s` on a fresh BFS with main + #1658 + this, laptop: 248 passed (8 instances of each stressor), 0 failed; x86 gcc2 VM: X32SOAK. `checkfs -c` after both without an error.
- `checkfs -c` after every volume above: 0 not allocated, 0 already set, 0 could be freed.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
