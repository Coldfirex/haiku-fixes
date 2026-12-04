kernel/vm: a device under its fair share does not wait for the global page quota

#15585 (cross-disk part). Writing a lot to a slow device (USB stick) stalls
small writes on every other disk, e.g. a 1-byte create on the NVMe system
volume waited 31 s. KDL: the NVMe writer sat in
ModifiedPageQueue::WaitIfOverQuota() <- do_cache_io() while sync flushed the
stick. Two bugs in the per-device modified-page quota (de0a0420a/3bfaa9129):

1. IsOverQuota() is true when the SUM over all devices exceeds the global
   quota (5 s), so one slow device's backlog makes every device wait until it
   drains. Now, over the global quota, a queue waits only if it holds at least
   its fair share: own estimate * active queues >= global estimate
   (sActiveQueueCount = queues with modified pages). A fast disk with little
   to write never waits for a slow one; N equally busy disks all still wait.
2. fLastAveragePageWriteDuration starts at 0, so until a device's first
   measured write run its estimate is 0 and it is not limited at all (2 GB were
   accepted in 6 s right after boot). Now 1000 us/page (~4 MB/s) until measured.

Also: ~ModifiedPageQueue() withdraws the queue's last reported count and
duration from the global totals (they leaked when a device's queue went away;
needed for the new counter).

Test:
- laptop (XPS 15 9560, USB stick + NVMe, fresh boot, 2 GB dd + sync with
  nvprobe timing creates on the NVMe volume): NVMe stall stock 31491, 30152,
  32824, 15380 ms -> fix 1 ms in all 4 (evidence-laptpw3/4.txt).
- boot time: stock 16.4-17.9 s (n=13), fix 16.9-17.8 s (n=11, one 24.6 s
  outlier); means 17.7 vs 17.4 s. No cost.
- BFS crash/fsync campaigns: 32-bit VM 109 60/60, 64-bit VM 108 60/60.
