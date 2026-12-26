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
