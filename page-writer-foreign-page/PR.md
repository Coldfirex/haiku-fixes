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

@@SOAK@@

## Known limits

@@LIMITS@@

Assisted-by: Claude Opus 5.5
