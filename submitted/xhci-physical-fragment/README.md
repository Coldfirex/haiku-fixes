xhci: keep physical bulk TDs within the current fragment

Likely root cause of the DVD "Babble detected" on ~400 KB reads that
usb-disk-optical-transfer-cap works around.

USB_MAX_FRAGMENT_SIZE is 384 KiB. For physical transfers, xhci put every
vector into one TD anyway, then counted 384 KiB as done and queued the
rest as a second TD after the device had already sent it. The second TD
started with zero-length TRBs for the emptied vectors (td_sim.py shows
the sizes). usb_disk only goes over 384 KiB with 2048-byte blocks
(256 x 2048 = 512 KiB), so only optical drives hit it.

Not proven on hardware: the code shows the mismatch, but not exactly how
it becomes Babble. Test: install this xhci, remove the 64 KiB cap
(rebuild usb_disk without optical-transfer-cap), play the DVD, grep
syslog for Babble.

Also adds slot/endpoint/completion code to "TRB ... was not found in the
endpoint" so we can tell stop-event noise from real lost events.
