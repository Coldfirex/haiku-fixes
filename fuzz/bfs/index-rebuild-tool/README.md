# idxfix: rebuild only damaged BFS indices

BFS's own check with only BFS_FIX_BPLUSTREES set: the block bitmap, names and
entries stay as they are, so inodes that cannot be opened lose nothing (see
../checkfs-enomem-repair). It looks first, and changes something only if
nothing but indices is damaged. A damaged B+tree of a normal directory would be
"other damage", so it stops. Not covered: an inode that cannot be opened in the
index pass would be missing from the rebuilt index (look for "Could not open
inode" in the syslog).

Tests, VM 108, unmodified nightly 2732 (bfs e4be21fa), 2026-12-16:
- images of 128 MB, 2500 nodes; size and name index, each with a duplicate count
  of -2 and with 8 blocks replaced by inodes of other files: 4 of 4 rebuilt,
  queries find the same number as before, file contents unchanged, checkfs clean.
- the boot volume, in use, 563114 nodes, both indices damaged in 8 blocks:
  rebuilt in 290 s incl. the look; queries as before (50 of 50, 1263 of 1263).

Found on the way: a query on a size/name index with a duplicate count of -2
crashes the stock kernel in TreeIterator::Traverse() (query-crash-stock.txt):
CountDuplicates() returns it as uint8 254. Check whether #1505 covers it.

After that rebuild the VM did not answer for 5 minutes after one hard reset.
BFS mounted normally in that boot's log, no panic or BFS error; no debugger
output was taken. The network deadlock (net-interface-lock-deadlock) would look
like this on the unfixed nightly, but it is not shown. Afterwards: checkfs -c
clean (563215 nodes), 100 of 100 files created after the rebuild found by query,
1263 of 1263 png, and 7 of 7 further hard resets came up with a network.

Laptop, boot disk, 2026-12-16 (user approved; stock nightly 2732): look: 592599
nodes, only "name" and "size" damaged; rebuild rc 0 in 52 s incl. the look, no
inode reported as unopenable. Afterwards: indices sound, checkfs -c 0 not
allocated, 0 already set, 5601 could be freed (as before); 200 of 200 files
created, found and gone from the index after deleting; *.png, *.txt, *.cpp, *.h
under /boot/home: query and find agree. Not restarted since.
