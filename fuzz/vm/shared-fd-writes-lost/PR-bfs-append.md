<!-- READY 2026-12-19: all testing done (x86_64 VM, x86 gcc2 VM, laptop t141), REVIEW.md done. Branch bfs-append-atomic 1412dfa1e9 on main 76688df9fd. -->
bfs: don't let two O_APPEND writes land at the same end of the file

`bfs_write()` read the file size for an `O_APPEND` write without a lock, and only then called `Inode::WriteAt()`. Two writers appending to the same file could both read the same size, and the second write overwrote the first. This is the case of several programs appending to one log file, each through its own descriptor.

The new `Inode::Append()` holds `fGapLock` exclusively from reading the size until the write is done. `WriteAt()` takes the lock again, which its write holder may do (`rw_lock` lets the holding thread lock again). The lock order stays as before: `fGapLock`, then the transaction, then the inode lock.

## Found by / Standard / Other systems

- **Found by:** `pwr` (below) while testing shared descriptors: writers that each open the file with `O_APPEND` kept about 21000 of 120000 lines.
- **Standard:** POSIX.1-2017 XSH `write()`: "If the O_APPEND flag of the file status flags is set, the file offset shall be set to the end of the file prior to each write and no intervening file modification operation shall occur between changing the file offset and the write operation."
- **Other systems:** Linux sets the position for `O_APPEND` under the inode lock (`generic_write_checks()` under `i_rwsem`). Haiku, AirOS and r5os have the same unlocked read of the size as RenkuOS. ext2, FAT, ramfs, NTFS and NFSv4 in RenkuOS read the size the same way; not changed here.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. Concurrent `O_APPEND` writers then lose data again as before.

## How this was tested

bfs built from main 76688df9fd with and without the commit; the md5 of the loaded kernel and BFS add-on was checked after each restart.

- **`pwr`** (6 writers x 20000 numbered 32-byte lines, every line checked, fresh BFS on a scratch disk, 2 rounds per mode), x86_64 VM, main kernel, lines kept of 120000:
  | mode | before | after |
  |---|---|---|
  | each writer opens the file with `O_APPEND` | 21655 / 20317 | 120000 / 120000 |
  | one inherited descriptor with `O_APPEND` | 22097 / 23734 | 120000 / 120000 |
  No torn or duplicated line, 1-2 s before and after. Writers sharing one descriptor without `O_APPEND` still lose lines with this commit alone: that is the kernel's descriptor position, fixed separately in #PRFDPOS; with both, all four modes keep 120000 / 120000.
- **x86 gcc2 VM**, same test: own `O_APPEND` descriptors 21201 / 23741 before, 120000 / 120000 after; one inherited `O_APPEND` descriptor 22680 / 22217 and 120000 / 120000. Soak: 62 passed, 0 failed before and after.
- **Real hardware**, Dell XPS 15 9560 laptop (x86_64), fresh BFS on a USB disk, nightly hrev60072+3092 package with the kernel and the BFS add-on replaced: before, all four modes kept about 20000 of 120000 lines (20021 to 20125); with this and the BFS fix, 120000 / 120000 in all four modes, 0-4 s per mode before and after.
- **Soak:** `stress-ng --class filesystem --seq 0 -t 15s` on a fresh BFS, x86_64 VM, before and after (with the kernel fix): 62 passed, 0 failed both; `checkfs -c` without an error.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
