libnvme: only disable/fail the I/O queue pairs that are in use

nvme_ctrlr_reset() and nvme_ctrlr_fail() loop over all ctrlr->ioq[0..io_queues),
but ctrlr->ioq is calloc()ed for the controller's maximum (64 on QEMU) and only
the queue pairs the driver takes are constructed. In the others qpair->ctrlr is
NULL, and nvme_qpair_disable() dereferences it:

    PANIC: vm_page_fault: unhandled page fault in kernel space at 0x18
      nvme_qpair_disable + 0x2c <- nvme_ctrlr_reset + 0x64 <- ...

Walk ctrlr->active_io_qpairs instead, the list nvme_ctrlr_reset() already uses
to re-create the queues. nvme_ctrlr_detach() has the same loop but calls
nvme_qpair_destroy(), which returns early when qpair->ctrlr is NULL.

Unreachable with the stock nvme_disk (a reset only happens on namespace
attach, which is not used); nvme-timeout-reset makes it reachable, so this goes
first. Evidence: the panic above, VM 108 with the timeout-reset patch without
this fix (log: evidence-panic.txt); with it, no panic in 25 resets.
