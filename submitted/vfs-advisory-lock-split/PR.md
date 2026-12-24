Submitted as #1953.
Title: vfs: fix two POSIX byte-range lock bugs
Branch: vfs-advisory-lock-split (2 commits on main e9177c259c)

## Summary

Two bugs in the kernel's own POSIX advisory locks (`fcntl()` `F_SETLK`/`F_GETLK`, used by every file system without its own lock hooks):

- **Unlocking the middle of a lock lost its upper part.** `release_advisory_lock()` divides the lock in two, but it cut the first part before copying the old end into the second, so the second part ended below its start and matched nothing. After locking bytes 0-99 and unlocking 40-59, another process could lock 60-99. POSIX requires both remaining parts to stay locked. A program that relies on this, for example one that locks a whole record table and then frees one record, could have two writers in the same range.
- **`F_GETLK` reported a read lock as conflicting with another read lock.** `test_advisory_lock()` set the caller's type to `F_UNLCK` before it looked at it, so the shared case was never seen. Asked whether a read lock could be placed next to another team's read lock, `F_GETLK` answered `F_RDLCK`, although `F_SETLK` then granted the lock. POSIX says `F_GETLK` returns `F_UNLCK` when the lock could be placed.

One commit each. Unlocking all of a lock, its start or its end was already right and does not change.

## Found by / Other systems

- **Found by:** reading the lock code while looking into an unrelated `ASSERT` in `free_vnode()`, then confirmed with two small test programs (in How this was tested).
- **POSIX:** XSH `fcntl()`, "F_SETLK" (unlocking a part of a locked section) and "F_GETLK" ("If no lock is found that would prevent this lock from being created, then the structure shall be left unchanged except for the lock type, which shall be set to F_UNLCK").
- **Other systems:** Linux, FreeBSD and macOS keep both parts and answer `F_UNLCK` here. Haiku master and air/OS have both bugs in the same code. R5OS's distro kernel already takes the end before the cut (first bug), but has the second. No open or merged RenkuOS PR covers either.

## Revert plan

Revert either commit or both; they are independent and only change these two functions in `src/system/kernel/fs/vfs.cpp`. Nothing depends on them.

## How this was tested

Test programs: `lockcases` locks 0-99, unlocks a range (all, start, end, middle, all with length 0), and a child probes ten 10-byte windows with `F_SETLK`; `getlkrd` holds a read lock on 0-99 in one team and asks `F_GETLK` from another for a read lock and a write lock. Then stress-ng `--fcntl 2 --lockf 2 --flock 2 -t 60s --verify`. Two kernels built from main fe316a2968 on the same machine with the same compiler, without and with the two commits (the lock code is the same in main e9177c259c), on nightly hrev60072+3596 (main 4e920a21cf, built 2026-12-22), stock `bfs`; md5 of the loaded kernel checked after each reboot. Two rounds per kernel:

| | without | with |
|---|---|---|
| unlock 40-59 of 0-99: bytes 60-99 | free for others (wrong) | still locked |
| unlock all / start / end / length 0 | right | right |
| `F_GETLK` read next to a read lock | `F_RDLCK` (wrong) | `F_UNLCK` |
| `F_GETLK` write next to a read lock | `F_RDLCK` | `F_RDLCK` |
| stress-ng fcntl, lockf, flock with `--verify` | passed | passed |

- x86_64 VM (Proxmox, SSD): the table above, 2 rounds each.
- Laptop (Dell XPS 15 9560): the same, 2 rounds each.
- x86 gcc2 hybrid VM (Proxmox, spinning disk), nightly hrev60072+3596 (built 2026-12-22), kernel built on the VM: the same, 2 rounds each (test programs built with the x86 secondary compiler).
- No KDL, panic or assertion in the serial logs or the syslog.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
