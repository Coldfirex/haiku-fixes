fs_shell: two one-line fixes (atomic_get_and_set() wrapper, touch and fd 0)

1. fssh_api_wrapper.h defines atomic_get_and_Set (capital S) since
   the import (still present in upstream Haiku), so bfs_shell (the image build tool) stops compiling as soon as
   BFS calls atomic_get_and_set(). Nothing calls it on main yet; the BFS
   fsync series does, so this must go in first.
2. Import of upstream 749198b508 "fs_shell: fix create_file() rejecting fd 0"
   (Haiku ticket #20525; cherry-pick -x, original author, ledger row in
   UPSTREAM.md). create_file() ("touch") treated file descriptor 0 as an error. In bfs_shell
   no other file is open, so the first file opened gets 0: touch reports
   "Failed to make file ...: No error" although the file was created, and
   never closes it, so the volume then fails to unmount ("Device/File/
   Resource busy").

Test: fs_shell_touch_test.sh <bfs_shell> (touch on a fresh volume, quit,
remount, ls). Laptop, x86_64, bfs_shell built at RenkuOS main:
- main: FAIL 3/3 ("Failed to make file: No error", unmount busy)
- with the fixes: PASS 3/3
Typo: bfs_shell builds with and without it on main (0 errors); with the fsync
series it fails to build without it (atomic_get_and_set undeclared).
