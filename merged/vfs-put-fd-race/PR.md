When a volume is unmounted by force, its file descriptors are marked as disconnected, and `put_fd()` closes and frees the object behind such a descriptor as soon as only the descriptor's slots still refer to it. `put_fd()` gave up its own reference before it decided this. A `close()` at the same time could then do the same a second time, or use and free the descriptor while `put_fd()` was still working on it. The result is a kernel panic, for example the one in #1552: BFS is asked to free the same cookie twice.

`dd` can hit this because it opens its output, calls `dup2()`, and closes the first descriptor. For a moment two slots share one descriptor. If the forced unmount comes in while `close()` has emptied the first slot but not yet given up its reference, both sides close the file.

What changes:

- `put_fd()` keeps its reference until it is done. It marks the object as closed with a bit in `ref_count`, in the same compare-and-swap that checks that nobody else uses the descriptor, so only one thread can do it.
- `close_fd()` and `deselect_select_infos()` hold a reference while they use the object, and leave it alone if the bit is set.
- `select_fd()` holds a reference for the open count it adds. Without it, `put_fd()` could take the descriptor for unused while it was being selected.
- `disconnect_fd()` and `fcntl(F_SETFL)` change the open mode atomically, so that `F_SETFL` cannot undo the disconnect.

**A second panic, fixed here too:** it needs no race. A program waits in `poll()` on a file, the volume is unmounted by force, and the program closes the file. `deselect_select_infos()` then reads `descriptor->ops`, which the early close has set to `NULL`.

Not changed: if a `dup()`, `fork()` or `SCM_RIGHTS` transfer adds a slot at the same moment as the last `put_fd()`, nobody closes the object early, and the forced unmount waits until the descriptor is closed, as before.

Rebased on main b8a7df3ab9: #1444 added two assertions to `close_fd()`, and both are kept. The rest of the change is the same as before the rebase.

Fixes #1552.

## Other systems

Haiku master, air/OS and R5OS have the same code (checked 2026-12-17).

## Revert plan

Revert the commit. Nothing depends on it; both panics are then possible again.

## How this was tested

The race is rare: the load from #1552 (four `dd` loops, create/rename/delete, `unmount -f` after 4 s) ran 75 rounds on unchanged main without a panic. Test kernels with added delays make it reliable. "Delay" waits 1 s before `put_fd()` clears `ops`; "exact" waits 0.5 s at the start of the early close, and 20 ms in `close()` of a file that is open in another slot. These delays are not part of this PR.

Every round makes a new BFS volume, uses it, and unmounts it by force. x86_64 is main 535b0729ea. x86 gcc2 is c95e3026c6, the source of the installed build hrev60072+2732, with #1311 and #1361.

| Test | Delays | x86_64 without | x86_64 with | x86 gcc2 without | x86 gcc2 with |
|---|---|---|---|---|---|
| threads call `dup()` and `close()` on the file | delay | panic, round 1 | 70 of 70 pass | panic, round 4 | 10 of 10 pass |
| `close()` while threads write to the file | delay | panic, round 1 | 70 of 70 pass | panic of #1552 | 10 of 10 pass |
| `close()` after `poll()` | delay | panic, round 1 | 3 of 3 pass | panic | 3 of 3 pass |
| `close()` after `poll()` | none | panic, round 1 | 3 of 3 pass | panic | 3 of 3 pass |
| load of #1552 with 64 KiB files | exact | panic in `dd` | 40 of 40 pass | not run | not run |
| threads call `dup()` and `close()` on the file | none | 20 of 20 pass | 20 of 20 pass | 20 of 20 pass | 20 of 20 pass |
| load of #1552 | none | 75 of 75 pass | 30 of 30 pass | 15 of 15 pass | 30 of 30 pass |

- In the panic in `dd`, the log shows the early close of the same descriptor twice, and the stack is `fd_reopen()` → `close()` → `put_fd()`, as in #1552.
- `checkfs` finds no lost or doubly used blocks after any of the runs that passed. After the `dd` loads it can report 2 blocks that could be freed, with and without the change.
- After the rebase, with the assertions of #1444 (both x86_64 and x86 gcc2, kernel of 9670f75f3e): `dup()`/`close()` 20 of 20, `close()` with writers 20 of 20 and `close()` after `poll()` 3 of 3 with the delay; `close()` after `poll()` 3 of 3, the load of #1552 10 of 10 and the stress runs below without delays. No panic, no failed assertion, `checkfs` as below.
- General stress with the change, no delays, on both VMs: the `stress-ng` stressors dup, poll, fcntl, sockpair, pipe, fork, open and lockf, 4 instances for 30 s each, all pass. The sockfd and epoll stressors ended at once, so they show nothing. The close stressor crashes in its own code on this `stress-ng` build, on unchanged main as well (a thread stack overflow), so it gave no result.
- Cost, since `put_fd()` runs in nearly every file system call: `fcntl(F_GETFL)` in a loop on the x86_64 VM, median of 10 runs in ns per call, without and with the change: 124.8 and 124.2 with one thread, 122.8 and 125.3 with one thread on a descriptor opened before, 95.7 and 81.8 with four threads on their own descriptors, 119.7 and 107.1 with four threads on one descriptor. No slowdown was measured beyond the spread between runs.

Not tested: real hardware, other file systems, arm64.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
