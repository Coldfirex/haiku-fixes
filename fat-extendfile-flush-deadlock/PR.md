Two bugs in the same place in the FAT driver. When memory is nearly full, extendfile() calls vn_fsync_buf() after adding a cluster to a file or directory, with the node lock held.

1. Kernel panic for a directory. extendfile() also grows directories (createde() when a new entry needs another cluster), and a directory has no file cache: vn_fsync_buf() called file_cache_disable(NULL), a page fault at 0x0 in file_cache_disable(). Creating files and directories on a FAT volume while stress-ng held most of the memory panicked the stock driver within a minute in every run, on x86_64 and on 32-bit (dosfs_create / dosfs_mkdir -> createde -> extendfile -> vn_fsync_buf -> file_cache_disable). A directory's blocks are in the block cache, which writes them itself, so vn_fsync_buf() now does nothing for a node without a file cache.
2. Deadlock for a regular file. file_cache_disable() waits for busy pages. A page writer that made one of the file's pages busy can be waiting for the same node lock in dosfs_io(), so both stop for good, and other writers queue up behind the FAT lock (seen with stress-ng revio plus large cp copies under low memory). vn_fsync_buf() now writes the file back with file_cache_sync(), which skips busy pages (the page writer's own loop leaves busy pages alone), so it never waits for them; written pages can be freed, which is what the call is for. bwrite() in the same port uses file_cache_sync() in the same way when the file is not being resized; here the file is being resized, which is safe because the old code wrote the same pages back at this point too (through FlushAndRemoveAllPages()), and with v_sync set the writes run in the calling thread.

The same code is in upstream Haiku, R5OS and air/OS. No open RenkuOS PR fixes these two bugs.

The second commit calls vn_fsync_buf() once per extendfile() call instead of after every new cluster (found in review). file_cache_sync() keeps clean pages, so each further call went through all pages of the file again with the volume's FAT lock held, and had nothing new to write from this call: while the file is being resized, its new clusters don't add modified pages to the file cache.

## Known limits
- Under low memory, each extendfile() call still syncs the whole file once, under the node lock, as the FreeBSD code it follows does (file_cache_disable() did the same writes and then also dropped the cache).

## Revert plan
Two commits, in src/add-ons/kernel/file_systems/fat/bsd/kern/vfs_vnops.c and in extendfile() (bsd/fs/msdosfs/msdosfs_fat.c); nothing else depends on them. The second can be reverted alone. git revert of both brings back the old vn_fsync_buf() (and with it the panic and the deadlock above). No on-disk format or interface change.

## How this was tested
Workload: a FAT volume (a 2 GiB image, or a USB-sized FAT partition on the laptop) under create/rename/directory churn (stress-ng dentry 4, dir 2, rename 2, verify) and then stress-ng revio 2 plus repeated large cp copies, while stress-ng --vm holds about 90% of memory; 25 minutes per run. Kernel, bfs and fat built from the same tree, A = fat from main, B = fat with the first commit; md5 of every installed binary checked against the build before each run; checkfs on /boot after every run.
- x86_64, VM 108 (Proxmox, 4 GiB): A panicked within 1 minute in 2 of 2 runs (the trace above). B passed 2 of 2 runs, then a soak of 5 more back-to-back runs (about 2 hours): no panic, no hang, all churn passed, 296-376 cp copies per run, checkfs exit 0 every time.
- 32-bit, VM 109 (x86_gcc2 + x86 secondary): A panicked within 1 minute in 2 of 2 runs (same trace, dosfs_create). B passed 2 of 2 runs: churn and revio passed, 847 and 1264 cp copies, no panic.
- Real hardware, laptop (x86_64, 32 GiB, NVMe), first commit only: 2 runs with free memory down to about 1 GB: no panic, no hang, churn passed, about 3400 cp copies per run, checkfs exit 0.
In some runs (A and B alike) one revio instance reports "ftruncate failed ... Interrupted system call" in the last second: that is the end-of-run SIGALRM interrupting ftruncate() (stress-ng sets no SA_RESTART), not this change.
- Second commit, growing a file from 1 GiB to 3 GiB (truncate -s 3G) under stress-ng --vm at 90%, 32-bit VM, 3 runs: 57.2, 20.2 and 9.2 s with the first commit only, 18.7, 8.6 and 8.6 s with both.
- Longer load with both commits (stress-ng dentry --verify, revio, hdd, fallocate, with --vm at 60%): 8 parts of 6 minutes on 32-bit and 8 on x86_64, then 25 parts of about 75 s on each: no panic, no hang. An earlier x86_64 run stopped answering; a rerun with state capture stopped in the same way with only the first commit, and the kernel debugger showed a deadlock in the vnode table, not in FAT (fixed by #2232). The 25-part runs had that fix.
- Both commits, new runs on 2026-12-30: a 600 MB FAT image file, 6 programs that create, write, read back and remove files, while another program takes nearly all memory and swap.
  - Real hardware, laptop (x86_64, 32 GiB, NVMe; build 4281 with the FAT driver from main, #1772 and a WiFi driver fix): 5 minutes with normal memory and 3 rounds of 10 minutes with 0 to 4 MB free at the lowest point. No panic, no hang, no wrong data; all 5413 files were correct before and after mounting again, and fsck.fat found nothing.
  - x86_64 VM, build 4859, FAT driver from main: deadlock in the first round. The stacks show bug 2: extendfile() -> vn_fsync_buf() -> file_cache_disable() waits for busy pages, and two writers and the page writer wait for the FAT lock. With both commits: 5 minutes with normal memory and 2 rounds of 10 minutes with 1 MB free at the lowest point, no hang, no wrong data, all 2373 files correct before and after mounting again, fsck.fat found nothing.
  - 32-bit VM, same build, FAT32: the same deadlock with the FAT driver from main, with the same stacks (all programs stood still for 28 minutes with 1.4 GB free again). With both commits: 5 minutes with normal memory and 2 rounds of 10 minutes with 0 to 2 MB free at the lowest point, no hang, no wrong data, all 2570 files correct before and after mounting again, fsck.fat found nothing.

Wrong data seen in those runs: dentry --verify sometimes read wrong data from a new file, which is why this PR went back to draft. This change doesn't cause it. It also happened with a test build whose vn_fsync_buf() does nothing at all. On main, a signal during a small write to a FAT file can lose the data while write() reports success; #1772 fixes that. In 25 parts each, dentry read wrong data in 17 (x86_64) and 16 (32-bit) without #1772, and in none with it. The stock driver panics under this load before the wrong data shows.

Base: branch on top of main bac79fed01, merges cleanly with current main 48171a5997. #2450 also changes extendfile(), for another bug (how it finds the end of a long file on FAT32); the two merge cleanly in either order.

Assisted-by: Claude Opus 5.5
Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)

