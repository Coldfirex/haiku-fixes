bfs: flush the drive cache before moving the log start

A finished transaction's blocks may still be in the drive's write cache when
the block cache reports them written. Moving the log start past their entry
before they are on the medium lets a crash or power loss leave a transaction
that is neither replayed nor complete. Flush the drive cache first.

Split out of the fsync series (f115e6db5); applies alone on main. Upstream
Haiku has the same code (no flush in _TransactionWritten()).

No deterministic test: it needs a drive cache that loses writes on power
loss, which neither the VMs (cache=none) nor bfs_shell model.
Crash campaigns (kernel; VM 109 x86, VM 108 x86_64; checkfs only, since
without the fsync series no BFS keeps fsync()ed data), against stock main as
baseline, see evidence-campaigns.txt:
- normal: 20/20 crashes clean on both, same as stock.
- near-full (64 MB free): every variant, stock included, corrupts within the
  first two crashes. That is stock behaviour (freed blocks are reused before
  the freeing transaction is in the log; fixed later in the fsync series,
  fcbafad80), not caused by this change.
