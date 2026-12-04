nvme_disk: reset the controller when a command times out, then resubmit once

A controller that stops posting completions hangs nvme_disk forever: after the
first 5 s interrupt timeout await_status() switches to polling and polls without
a deadline (and its backoff (1 << timeouts) overflows after ~22 waits). The old
4-timeout failure path completed the commands without a reset, so a late
completion could land in a reused request.

- 30 s deadline per command (NVME_COMMAND_TIMEOUT); polling backoff capped.
- On the deadline: reset the controller once (per-device reset_lock and
  reset_count, so concurrent waiters reset only once) through the new
  nvme_ctrlr_reset_hung() in libnvme; if a reset already failed, fail what has
  been submitted since.
- After the reset, poll every qpair so libnvme re-enables it and aborts the old
  commands *before* anything is resubmitted.
- I/O requests and flushes that failed because of a reset are resubmitted once;
  trim is not.

Needs nvme-ctrlr-reset-unused-qpairs first.

Test (VM 108, x86_64, QEMU NVMe scratch disk; nvme-stall*.debug.diff add a KDL
command "nvme_stall reset|<s>|0" that ignores completions; nvtest.sh, nvsoak.sh,
kdlcmd.c drive it):
- stock + stall: 256 MB write still hung after 150 s; finished when the stall
  was lifted by hand.
- fix + stall: 3 writes, 1 read, 1 timed 40 s stall: each recovered in 31-33 s
  (one reset, 1-2 resubmissions), md5 OK (evidence-vm108.txt).
- concurrent soak, 20 rounds of 4 writers + 1 cold reader during the stall:
  all rounds 32-33 s, 100/100 md5 OK (evidence-vm108-soak.txt).
- x86_64 builds with 0 errors and the stock 12 warnings. (nvme does not build
  on x86 at all, stock included.)
Not covered: a reset on real hardware; the reset-failure path (QEMU always
resets successfully).
