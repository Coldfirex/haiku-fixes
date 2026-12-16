# checkfs repairs the bitmap even when inodes could not be opened

Found 2026-12-16 on VM 109 (x86 gcc2, 4 GB RAM, kernel c95e3026c6 + fixes, bfs
= main + 20 fixes): `checkfs -c /boot` after 50 stress-ng stressors said "could
not be opened" for over 70 directories and "816129 blocks could be freed". The
syslog has "Could not open inode at ...: Out of memory" about 1500 times and
"low resource address space: normal -> note -> warning"; 3.8 GB RAM were free.
The disk is fine: the directories open normally afterwards.

By reading, not tried (only -c was used):
- FileSystemVisitor pushes all subdirectories with a reference, so a big tree
  needs a lot of kernel memory; tight on 32-bit.
- CheckVisitor::OpenInodeFailed() sets the status to B_OK for B_NO_MEMORY and
  the check goes on.
- CheckVisitor::WriteBackCheckBitmap() then writes its bitmap if
  BFS_FIX_BITMAP_ERRORS is set. Blocks of everything below an inode that was
  not opened count as free: `checkfs` without -c would give them away.
Code as in main; Haiku and the forks not compared yet.
To do: fresh boot, and bfs without our fixes; repair on a scratch volume with
many directories; fix idea: do not write the bitmap when an inode could not be
opened for another reason than being invalid.
