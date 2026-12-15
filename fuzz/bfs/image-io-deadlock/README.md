# BFS: deadlock between bfs_io() and a write to the same file (finding Z)

Seen 2026-12-15, VM 109 (x86 gcc2, nightly kernel hrev60072+2732, bfs = test
merge bfs-all21), cycle 65 of full.sh: a BFS image FILE on the BFS boot
volume, filled by 4 writers, with sync and checkfs. SSH stopped answering, ping
worked, both CPUs idle. None of our branches touches bfs_io() or its hooks;
the function is the same in RenkuOS main, haiku/haiku, air/OS and R5OS. Reproduced
on the unmodified nightly the same day, see below.

Lock 0xdfc51b7c, "bfs inode" (the image file): no holder, 1 active reader,
waiting: 17 (write), 417 (read), 54 (read).
1. bfs_io() takes the inode's read lock and keeps it until the I/O is finished
   (iterative_io_finished_hook()). That is the active reader.
2. Thread 17 "block notifier/writer" writes blocks of the inner volume to the
   file: bfs_write -> Inode::WriteAt -> rw_lock_write_lock: waits.
3. Thread 54 "scsi notifier 2" reports finished I/O of the boot disk. The
   finished request was part of an inner do_iterative_fd_io(), so it starts the
   next part itself: do_iterative_fd_io_iterate -> vfs_vnode_io -> bfs_io ->
   read lock of the same file: waits behind the writer.
4. The request from 1 can only be reported finished by thread 54. (Read from
   the code and the traces; which request holds the lock was not looked up.)
All I/O of the boot disk then waits (bash, registrar in IORequest::Wait()).

Related: finding T (../vfs-iterative-io), where the same nesting overflows the
stack. Both come from starting new file system I/O in the notifier thread.
T's fix does not obviously cover this: it must not call bfs_io() from the
notifier. To do: read T's fix for that, reproduce on stock, then decide on one
fix for both.

How the traces were taken: kdl109.sh, kernel debugger keys through Proxmox,
output read from guest memory (works with the virtio display, without reset).

T's fix read (228860541b): it does NOT cover this. It moves the next iteration
to the call that is still scheduling; here no call is scheduling any more (the
disk is asynchronous), so the notifier thread runs the iteration as before.
Directions for a fix, none chosen: run the iteration on a worker thread when
called from a notifier; or have bfs_io() not wait for the inode lock there.

## Reproduced on the unmodified nightly (2026-12-15)
VM 109 rolled back to hrev60072+2732 (kernel 5106ec28, bfs aa58bc87):
zrepro.sh = full.sh in a loop, 64 MB image file on /boot, 4 KiB blocks. Stopped
answering after 3 cycles. Same picture (kz-waiting.txt, kz-bt.txt): the image
file's "bfs inode" lock has 28 active readers; thread 17 "block
notifier/writer" waits to write, thread 54 "scsi notifier 2" waits to read in
bfs_io(), called from do_iterative_fd_io_iterate().
So an existing bug, triggered in minutes; our 20 BFS fixes have no part in it.
