Howdy!

This PR also fixes a build failure that looks like a full disk. On main, `ld` can fail with `final link failed: No space left on device` while there is plenty of space, mostly right after a restart.

- `ld` maps its input files and writes from that memory. If those pages aren't loaded yet, `write()` fails with `Bad address`.
- `bfd_write()` in binutils sets `errno` to `ENOSPC` after any failed or short write, so `ld` reports a full disk.

I linked 150 object files with `ld -r`, 40 times on each kernel. Before each link, I mounted their volume anew, so that nothing was cached. x86_64, main 535b0729ea, 51 GiB free:

| | failed links |
|---|---|
| main | 39 of 40 |
| main with this PR (e9115135a3) | 0 of 40 |

Logging the error before `ld` replaced it showed `Bad address` in 5 of 5 failed links on main, with the buffer in an `mmap()` area. 32-bit isn't tested for this yet.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
