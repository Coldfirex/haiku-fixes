# checkfs cannot open healthy inodes: proof from the kernel debugger

Stock nightly 2732, x86_gcc2, VM 109, nothing else running (vm109-stacks-stock.txt):

- checkfs (397) holds the mutex "bfs journal" and waits in FileSystemVisitor::Next() ->
  get_vnode() for a busy vnode (up to 10 s, then B_BUSY, "could not be opened").
- The low resource manager (12) waits for that mutex: free_unused_vnodes() -> free_vnode() ->
  bfs_put_vnode() -> Transaction::Start(). It wants to trim preallocated blocks.
- The vnode undertaker is idle, so it is not the one here (first guess). It calls
  free_unused_vnodes() too, so it can get into the same place.
- Why then: low_resource shows "aspace: note", the kernel address space. That is tight on
  32-bit. Whether 64-bit gets there with a memory shortage is not tested.

The inode that checkfs waited for was not read out. That it is the one being freed follows from
the two stacks, it was not checked by its number.

vm109-stock-and-joint.txt: how often it happens. chkstack.sh, stallwatch.py: how it was caught.
