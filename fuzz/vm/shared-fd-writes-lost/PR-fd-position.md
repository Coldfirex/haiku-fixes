<!-- READY 2026-12-19: all testing done (x86_64 VM, x86 gcc2 VM, laptop t141), REVIEW.md done. Branch vfs-fd-position-lock 10bdbfdac1 on main 76688df9fd. -->
kernel/fs: give each write through a shared descriptor its own position

Threads, and processes after `fork()`, share an open file's position. `read()`, `write()`, `readv()`, `writev()` and `lseek()` took the position from the descriptor, did the I/O and stored the new position, without a lock. Two writers that took the same position wrote over each other's data. This is what happens with `sh script > log` when the script starts background jobs, or a multithreaded program logging to one file.

Each `file_descriptor` now has a mutex. These calls hold it while they use the descriptor's position (`fd.cpp`: `common_user_io()`, `common_vector_io()`, `_kern_read()`, `_kern_write()`, `_user_seek()`, `_kern_seek()`). It is not taken:
- when the caller passes a position (`pread()`, `pwrite()`, `readv_pos()`...);
- for pipes and sockets, which have no position (`pos == -1`);
- for character devices: a read from a terminal may wait for a long time and must not hold up a write to it (`get_new_fd()` doesn't set `atomic_pos` for them).

## Found by / Standard / Other systems

- **Found by:** a shell script whose output to one log file lost lines; then `pwr` (below): 6 processes writing 20000 numbered lines each through one inherited descriptor kept about 21000 of the 120000 lines.
- **Standard:** POSIX.1-2017 XSH 2.9.7 (Thread Interactions with Regular File Operations): `read()`, `write()`, `lseek()` and the others "shall be atomic with respect to each other in the effects specified in POSIX.1-2017 when they operate on regular files", the file offset included.
- **Other systems:** Linux takes `f_pos_lock` for regular files and directories (`FMODE_ATOMIC_POS`, `fdget_pos()`), since 3.14 (commit 9c225f2655e3). FreeBSD serializes the offset with `foffset_lock()` (`FOFFSET_LOCKED`). Haiku, and the AirOS and r5os forks, have the same unlocked code as RenkuOS.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. Writes through a shared descriptor then lose data again as before.

## How this was tested

Kernel built from main 76688df9fd with and without the commit; the md5 of the loaded kernel was checked after each restart.

- **`pwr`** (6 writers x 20000 numbered 32-byte lines, every line checked, fresh BFS on a scratch disk, 2 rounds per mode), x86_64 VM, lines kept of 120000:
  | mode | before | after |
  |---|---|---|
  | one descriptor, forked writers | 22624 / 21038 | 120000 / 120000 |
  | same with `O_APPEND` | 22097 / 23734 | 120000 / 120000 |
  | one descriptor, 6 threads | 20553 / 20021 | 120000 / 120000 |
  No torn or duplicated line, each mode 1-2 s before and after.
  Writers that open the file themselves with `O_APPEND` still lose lines with this commit alone (26724 / 22212): that is BFS reading the file size unlocked, fixed separately in #PRAPPEND.
- **x86 gcc2 VM**, same test: one descriptor 22583 / 21815 before, 120000 / 120000 after; with `O_APPEND` 22680 / 22217 and 120000 / 120000; 6 threads 20663 / 20421 and 120000 / 120000. Soak as below: 62 passed, 0 failed before and after.
- **Real hardware**, Dell XPS 15 9560 laptop (x86_64), fresh BFS on a USB disk, nightly hrev60072+3092 package with the kernel and the BFS add-on replaced: before, all four modes kept about 20000 of 120000 lines (20021 to 20125); with this and the BFS fix, 120000 / 120000 in all four modes, 0-4 s per mode before and after.
- **Soak:** `stress-ng --class filesystem --seq 0 -t 15s` on a fresh BFS, x86_64 VM, before and after (with the BFS fix): 62 passed, 0 failed both; `checkfs -c` without an error.
- `checkfs -c` after every `pwr` volume: 0 not allocated, 0 already set.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
