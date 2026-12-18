# kernel/vm: page writer rests when it can write nothing

Writing to files that are being removed can stop all writes to a disk for good, while the page writer uses a whole CPU. `stress-ng --revio 2` on /boot/home can do it within 30 s; the machine then has to be reset.

Three threads wait for each other:

- A write that grows a file holds the BFS journal, and waits until the disk has fewer modified pages.
- The thread that frees a removed file waits for the journal. The file's pages stay modified until it is done.
- The page writer cannot write those pages, because the file's vnode is being freed. It goes through its queue again and again without a pause, and logs `vnode ... is busy!` for the pages.

Now the page writer counts the pages it cannot write, and they no longer count against the limit the write waits for. So the write goes on, the journal becomes free, and the file can be removed. When the page writer finds nothing it can write, it tells the waiting threads and rests for 250 ms.

Ported from air/OS, commit 8e4cf38eac20 by jmgasper (MIT), in part. The commit message lists what differs.

## Found by / Standard / Other systems

Found with the stress-ng test `revio`. Seen again with `iomix`: the kernel debugger showed the thread that holds the journal, the one that waits for it, and the page writer's loop.

No standard applies. Haiku has the same loop. air/OS fixed it with the commit this is ported from.

## Revert plan

One commit, two files (src/system/kernel/vm/vm_page_writer.cpp and ModifiedPageQueue.h): `git revert` it. No merged change depends on it.

## How this was tested

On VMs with 2 CPUs, stress-ng on /boot/home, 8 runs of 30 s for each kernel (`revio`, and `revio` with `filerace`):

| | without this change | with it |
|---|---|---|
| x86_64 | 5 of 8 hung | 0 of 8 |
| x86_gcc2 (32-bit) | 2 of 8 hung | 0 of 8 |

On the 32-bit VM, `iomix` on a BFS image file, 3 min per run: 2 of 4 runs hung without this change, 0 of 3 with it and #1525.

Longer run on two disks, main 3e9fde9135 with only this change: 6 x 5 min of stress-ng and file copies with checksums on each architecture. No hang and no panic, `checkfs -c` found no damage, and the last file was the same after remounting. Of 1,112 copies on x86_64, one failed with an error because the small test disk was full; of 560 on 32-bit, none failed.

Write speed on real hardware (laptop, NVMe boot disk with BFS): the same kernel without and with this change, restarted 6 times in the order without, with, with, without, without, with, 3 passes each. Medians in seconds, without / with: 4 GiB sequential 13.40 / 13.25, 2 GiB overwrite 6.05 / 6.21, 4 parallel writers 9.27 / 8.30, small files 36.53 / 36.02, copying a tree 96.25 / 95.60, removing it 16.02 / 15.63, random 4 KiB writes 1.77 / 1.60. Only overwrite is slower (2.6 %), well inside its spread between runs (4.53-6.75 s without, 4.25-8.02 s with). Both builds used the same NVMe driver, with a fix for lost completions that is not merged yet: the stock driver can lose one under this load and stall the run. `checkfs -c` before and after a pass showed no change on either build.

## Known limits

- The `vnode ... is busy!` lines can still fill the log during such a load: about 870,000 (x86_64) and 1,040,000 (32-bit) in the longer run above. They no longer stop anything.
- Pages that cannot be written because the disk reports errors still count against the limit. That is a separate fix.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
