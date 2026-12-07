bfs: fix journal races that can make replay skip or misread a log entry

- The superblock's log end was written before the log entry itself was
  flushed, so a crash could leave a log end covering data never written.
  Flush the drive cache before updating it.
- A new entry was added to the entry list only after the log end included
  it, with a drive cache flush in between. If the previous entry finished
  writing back in that window, _TransactionWritten() saw no next entry and
  moved the log start to the log end, past the new entry, which was then
  neither replayed nor complete after a crash. Publish the entry and the log
  end together under fEntriesLock, and write the superblock under that lock
  in _TransactionWritten() too.

Split out of the fsync series (683740fc2); applies alone on main. Upstream
Haiku has the same code. Found by the fsync campaigns, where small, frequent
log entries make the window common.

Test (race-probe-*.debug.diff, evidence-race-probe.txt): a debug build reports when
_TransactionWritten() moves the log start to the log end while that log end
already includes an entry that is neither in the list nor written back (the
entry a crash would lose). Both builds get the same probe and the same pause
before the entry is published. 4 fsload workers, 120 s per run, VM 108
(x86_64), 300 ms pause:
- stock main: 7 hits in 13 runs
- with the fix: 0 hits in 13 runs
On VM 109 (x86, slower disk) neither build hit it in 13 runs each, and with a
20 ms pause neither hit it on either VM, so the window is narrow in practice.
The fix builds and passes the crash campaigns on x86 as well.
Crash campaigns (kernel; VM 109 x86, VM 108 x86_64; checkfs only, since
without the fsync series no BFS keeps fsync()ed data), against stock main as
baseline, see evidence-campaigns.txt:
- normal: 20/20 crashes clean on both, same as stock.
- near-full (64 MB free): every variant, stock included, corrupts within the
  first two crashes. That is stock behaviour (freed blocks are reused before
  the freeing transaction is in the log; fixed later in the fsync series,
  fcbafad80), not caused by this change.
