DRAFT, not submitted. Open: user approval.
Title: Stack: keep the size when Push() has no memory to grow the array
Branch: stack-push-no-memory

`Stack::Push()` raised `fMax` before calling `realloc()`. When that failed, it returned `B_NO_MEMORY`, but the next `Push()` found `fUsed < fMax` and wrote beyond the end of the old array.

Set `fMax` only after `realloc()` has succeeded.

## Found by / Other systems

- **Found by:** reading the code, after `checkfs` had run out of memory on a 32-bit VM. BFS uses this class for the directories still to be checked.
- **Other systems:** Haiku master, air/OS and R5OS have the same code as RenkuOS (checked 2026-12-16).

## Revert plan

Revert the commit. Nothing depends on it.

## How this was tested

- Built for x86_64 and x86 gcc2, and used by bfs in all `checkfs` tests of "bfs: don't wait for the journal in bfs_put_vnode() during a check".
- x86_64 VM, a small program that uses the kernel header with a `realloc()` that fails on purpose: without the change the second `Push()` reports success and writes 4 bytes beyond the array; with it both report "Out of memory", nothing is written beyond the array, and the stack works normally once there is memory again.
- The copy of the class for `bfs_shell` (`headers/private/fs_shell/Stack.h`) has the same change, and was not tested with a failing `realloc()`.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
