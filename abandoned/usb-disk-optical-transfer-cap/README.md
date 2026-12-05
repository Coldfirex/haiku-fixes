usb_disk: limit optical transfers to 64 KiB (experimental)

With raw-command + short-data-stage, a DVD plays but stalls: ~400 KB reads
fail with xHCI "Babble detected", then reset and 4 retries. This caps
optical transfers at 64 KiB to see if that avoids it. A test, not a
diagnosed fix. Apply on top of the other two usb_disk patches.
