nvme_disk: reset the controller when a command times out (v3)

The commit message in nvme-timeout-reset.patch describes the change and
its test results. Based on nvme-no-apst-quirk (RenkuOS #956) and
nvme-ctrlr-reset-unused-qpairs; submit after #956 is merged, as one PR
with the libnvme fix as the first commit.

History:
- v1: timeout, reset, resubmit once. First run panicked in libnvme
  (nvme-ctrlr-reset-unused-qpairs fixes that).
- v2: also sets the init features again after a reset.
- v3: the reset count is bumped at the start and end of a reset, and the
  resubmit check waits for a reset in progress. v2's read test lost a
  write: the reset aborted it before bumping the count, and the waiter
  checked in between (v1 had the same race, narrower).

Test files (VM 108, QEMU NVMe scratch disk "nvmtest01"):
- nvme-stall.debug.diff (on top of the patch) / nvme-stall-stock.debug.diff
  (on the stock driver): KDL command nvme_stall reset|failreset|<s>|0.
- kdlcmd.c runs a KDL command from a shell; nvtest.sh single test,
  nvsoak.sh / nvsoak2.sh soaks, nvtrim.sh full-disk fstrim, nvfail.sh
  failed reset.
- evidence-v1/v2/v3-*.txt: the runs.

Real hardware: SK hynix PC300 (laptop system disk), 5 resets, data intact
(evidence-v3-laptop*.txt; try1 stopped after its good round 1 on a script bug).
Open question, not from this change: after a failed reset, dd sees the
errors as short transfers (ENOSPC on write, 0 bytes on read) although the
driver fails the IORequest with B_DEV_NOT_READY.
