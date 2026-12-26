Draft: still being tested. I'll mark it ready for review once all testing and reviews are done.

## Summary

When memory runs out, the whole system can freeze for good, and the OOM killer never steps in. I hit this on a laptop, and the kernel debugger showed two threads waiting for each other:

- The low resource manager frees unused vnodes: `free_unused_vnodes()` → `free_vnode()` → `bfs_put_vnode()` → `Transaction::Start()`. It waits for the BFS journal.
- A write that makes a file larger holds the journal: `bfs_write()` → `Inode::WriteAt()` → `file_cache_write()` → `reserve_pages()`. It waits for free pages.

The OOM killer is a handler of the low resource manager too, so it never gets its turn.

This change frees the vnodes in a thread of its own. The low resource manager still waits for it, so vnodes are freed before the OOM killer looks at the memory, as before. Only when the thread has not gone through a single vnode for 5 to 10 seconds does it go on without the thread. The other handlers and the OOM killer then run, and the memory they free gets the write, the journal, and the new thread going again.

The fix is in the VFS, not in BFS, so it helps wherever a file system waits while it frees a vnode, not only for this lock, with the exception named under "Known limits". Vnodes are now freed at normal priority; the low resource manager runs at low priority.

## Known limits

- Writing back one very large modified file on a slow disk can take longer than 5 to 10 seconds. The OOM killer may then run during the write, while it used to wait for the end. It still only kills when its own limits are met.
- `block_cache::_LowMemoryHandler()` waits for the cache's lock, and its holder can wait for pages. The new thread can be that holder as well, for example when it trims a BFS file and the block cache needs a new slab. The low resource manager then gets stuck in that handler, and the OOM killer is not reached. This needs an even worse shortage, as the block cache may use the reserve for the system, and `main` has the same problem. I will fix it in a follow-up PR; the first part, resizing the hash tables without waiting, is already being written.

## Revert plan

Revert the commit. It touches only `src/system/kernel/fs/vfs.cpp`, and nothing depends on it.

## How this was tested

The freeze needs the shortage to hit while the journal is held, so I made that happen with a test-only change to BFS (not part of this PR, see [the patch](https://github.com/Coldfirex/haiku-fixes/blob/main/bfs-put-vnode-journal-wait/evidence/test-trigger.diff)) in both builds: a write that holds the journal reserves 1 GB more pages than are free, up to five times per run. Meanwhile, stress-ng (`--vm`, `--hdd`, `--dentry`) runs, directories are created and removed, and another program makes files larger. Both builds also contain #2232 and the slab fix from #2183, which get in the way of the same test otherwise.

| 10 min run | Without this change | With this change |
|---|---|---|
| x86_64 VM, 1 GB | frozen for good after one shortage it got through | got through three shortages (30, 57, and 181 s), OOM killer ended one stress-ng process, run finished |
| x86_gcc2h VM, 1 GB | frozen for good (2 of 2 runs) | got through one shortage (190 s), run finished |

These runs used the version before the last push. That push only changed what happens after the low resource manager gave up: a request that has not started yet is withdrawn, so that it does not free all vnodes when the shortage is already over. The runs are being repeated with it.

- The waits are long because the test asks for far more pages at once than any real write does.
- The debugger showed the same two threads and the same lock in the frozen builds as on the laptop.
- `checkfs -c /boot` afterwards, in all runs: exit status 0, 0 blocks not allocated, 0 blocks already set.
- With 512 MB, the x86_gcc2h build without this change froze as well, and the x86_64 build got through.

Still to do before this is ready: a longer soak without the test-only change, a very large modified file on a slow disk while memory is short, and a run on the laptop.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTUA5qDJqu2ns2WLZnP
