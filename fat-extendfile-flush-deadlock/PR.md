Title: fat: no panic or deadlock in vn_fsync_buf() under low memory

Two bugs in the same place in the FAT driver. When memory is nearly full, extendfile() calls vn_fsync_buf() after adding a cluster to a file or directory, with the node lock held.

1. Kernel panic for a directory. extendfile() also grows directories (createde() when a new entry needs another cluster), and a directory has no file cache: vn_fsync_buf() called file_cache_disable(NULL), a page fault at 0x0 in file_cache_disable(). Creating files and directories on a FAT volume while stress-ng held most of the memory panicked the stock driver within a minute in every run, on x86_64 and on 32-bit (dosfs_create / dosfs_mkdir -> createde -> extendfile -> vn_fsync_buf -> file_cache_disable). A directory's blocks are in the block cache, which writes them itself, so vn_fsync_buf() now does nothing for a node without a file cache.
2. Deadlock for a regular file. file_cache_disable() waits for busy pages. A page writer that made one of the file's pages busy can be waiting for the same node lock in dosfs_io(), so both stop for good, and other writers queue up behind the FAT lock (seen with stress-ng revio plus large cp copies under low memory). vn_fsync_buf() now writes the file back with file_cache_sync(), which skips busy pages (the page writer's own loop leaves busy pages alone), so it never waits for them; written pages can be freed, which is what the call is for. bwrite() in the same port already uses file_cache_sync() this way.

The same code is in upstream Haiku, R5OS and air/OS. No open RenkuOS PR touches this code.

## Known limits
- Under low memory, every cluster added to a file still syncs that whole file, under the node lock, as the FreeBSD code it follows does. That is slower than needed for a big file that grows cluster by cluster while memory is low, but it was already so before this change (file_cache_disable() did the same writes and then also dropped the cache).

## Revert plan
One commit, one function in src/add-ons/kernel/file_systems/fat/bsd/kern/vfs_vnops.c; nothing else depends on it. git revert of the commit brings back the old vn_fsync_buf() (and with it the panic and the deadlock above). No on-disk format or interface change.

## How this was tested
Workload: a FAT volume (a 2 GiB image, or a USB-sized FAT partition on the laptop) under create/rename/directory churn (stress-ng dentry 4, dir 2, rename 2, verify) and then stress-ng revio 2 plus repeated large cp copies, while stress-ng --vm holds about 90% of memory; 25 minutes per run. Kernel, bfs and fat built from the same tree, A = fat from main, B = fat with this commit; md5 of every installed binary checked against the build before each run; checkfs on /boot after every run.
- x86_64, VM 108 (Proxmox, 4 GiB): A panicked within 1 minute in 2 of 2 runs (the trace above). B passed 2 of 2 runs, then a soak of 5 more back-to-back runs (about 2 hours): no panic, no hang, all churn passed, 296-376 cp copies per run, checkfs exit 0 every time.
- 32-bit, VM 109 (x86_gcc2 + x86 secondary): A panicked within 1 minute in 2 of 2 runs (same trace, dosfs_create). B passed 2 of 2 runs: churn and revio passed, 847 and 1264 cp copies, no panic.
- Real hardware, laptop (x86_64, 32 GiB, NVMe): B, 2 runs with free memory down to about 1 GB: no panic, no hang, churn passed, about 3400 cp copies per run, checkfs exit 0.
In some runs (A and B alike) one revio instance reports "ftruncate failed ... Interrupted system call" in the last second: that is the end-of-run SIGALRM interrupting ftruncate() (stress-ng sets no SA_RESTART), not this change.
Base: nightly hrev60072 build 3596, branch on top of main bac79fed01 (merges cleanly with current main; no FAT changes since).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
