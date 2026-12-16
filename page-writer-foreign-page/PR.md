# kernel/vm: page writer must not take pages of another queue

Writing a lot to two disks at once can panic the kernel: `page fault, but interrupts were disabled` in `set_page_state()`, called by `PageWriteWrapper::Done()`.

Each disk has its own queue of modified pages and its own page writer. The writer takes a page from its queue, then locks the page's cache. Until it has the lock, the page can be freed and used again for a file on another disk. If it is modified there already, the writer took it for one of its own, and moved the modified pages that follow it in that file to the end of its own queue, while they were in the other one. That broke the links of both queues, and removing one of the pages later crashed.

Now the writer checks, with the cache locked, that the page still belongs to its queue.

## Found by / Standard / Other systems

Found by a stress-ng run (`revio` and `filerace`) on two disks at once. In the kernel debugger, a page of a file on /boot was the last entry in the other disk's queue, while the next page of the same file was still in the right one.

No standard applies. Haiku has the same check, and the same bug.

## Revert plan

One commit, 9 lines in src/system/kernel/vm/vm_page_writer.cpp: `git revert` it. Nothing depends on it.

## How this was tested

On VMs, main 4641666a1f, x86_64 and x86_gcc2 (32-bit), two disks written at once: stress-ng (`revio`, `filerace`, `hdd`) on both, and file copies with checksums.

The panic is rare: seen once by chance, then not in 3 more runs on each VM. To show the cause, I built a test kernel (not part of this PR) that waits 5 ms before locking the cache of every 256th page and, if the page was freed meanwhile, until it is in use again. It also logs each page that belongs to the other queue.

| test kernel, 10 min per run | runs | wrong pages logged | panics |
|---|---|---|---|
| x86_64, without this change | 2 | 1 | 1, on the next log line |
| x86_64, with it | 2 | 2, both skipped | 0 |
| 32-bit, without this change | 2 | 0 | 0 |
| 32-bit, with it | 2 | 0 | 0 |

Without the added wait, 30 min of stress-ng and file copies on both disks with this change: no panic on either, same checksums after remounting, `checkfs` clean. Of 1,120 copies on x86_64 none were bad; of 602 on 32-bit one failed because the disk was full.

## Known limits

- The panic was seen on x86_64 only. An earlier test kernel with a shorter wait logged one such page on 32-bit, too.
- The tested kernels also had a second page writer change of mine (to be submitted separately); the test kernels in the table had a fix for an I/O deadlock as well. Neither changes this check.
- Two runs of another test kernel, with a 20 ms wait, ended with a VM that no longer answered, one without and one with this change. I did not find out why. The wait slowed all writes down a lot.

Assisted-by: Claude Opus 5.5
