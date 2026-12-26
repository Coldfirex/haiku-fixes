# bfs-put-vnode-journal-wait: BFS journal deadlock under low memory (3 commits, not tested yet)

Branch (local) on main c639abb951: vfs (removed nodes go to the undertaker), bfs (no trim when memory is low, only try the journal),
bfs (truncate() trims a file nobody has open). Diagnosis: IN-PROGRESS.md. Haiku, air/OS and R5OS have the same bfs_put_vnode() code.
## Review 1 (renkuos-code-reviewer, first version with only the bfs_put_vnode() change)
- Blocker, confirmed: free_unused_vnodes() writes a node back without marking it busy; if it is removed meanwhile, bfs_remove_vnode() runs in
  the low resource manager and waits for the journal. Fixed by the vfs commit.
- Confirmed: with the low memory check, a file grown by truncate() keeps its preallocated blocks (up to 1/16 of its size) for long. Fixed by
  the third commit.
- Open, not shown to hang: if memory runs out after the check, trimming itself can wait for pages with the journal held.
- To check (bfs-reset): undertaker waiting for the journal during unmount; write_stat() trim against an open() of the same file.
## Tests
jdl-108.sh (VM 108, x86_64): base = main + vnode-table-no-wait + #2183, fix = + these 3 commits, 2 runs each of 40 rounds. Queued.

## First pair on VM 108 (x86_64, jdl-108.sh, 2026-12-26 08:27 to 09:50): freeze NOT reproduced
40 rounds each: growing writes, thousands of files grown with truncate(), directories, and stress-ng taking all memory but 40 MB.
| build | rounds | freeze | failed disk I/O | checkfs -c /boot after |
|---|---|---|---|---|
| without the fix (kernel f8e2efed, bfs 9f6f2c1f) | 40 | no | 0 | exit 0, 0 not allocated, 0 already set |
| with the fix (kernel d1536f4c, bfs 6401bce7) | 40 | no | 0 | exit 0, 0 not allocated, 0 already set |
This shows no harm from the fix, but does not prove it: the build without the fix did not freeze either. The only freeze so far is
the one on the laptop (seen in KDL). Second pair running. Next: jdf-108.sh, the same A/B with a test-only change in both builds that
makes a growing write hold the journal under low memory until bfs_put_vnode() wants to trim a node.

## Second pair on VM 108 (x86_64, 2026-12-26 09:50 to 11:07): again no freeze
40 rounds each, both builds: no freeze, 0 failed disk I/O, lowest free memory 4 MB (without the fix) and 10 MB (with it), about 280,000
files grown with truncate() per build with 0 errors and 0 wrong sizes, checkfs exit 0 with 0/0. Forced timing runs: jdf-108.sh (x86_64)
and jdf-109.sh (32-bit).
