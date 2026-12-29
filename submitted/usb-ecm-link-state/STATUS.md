# usb_ecm: real link state and gigabit speed

Draft PR: https://github.com/RenkuOS/Source/pull/2393, branch usb-ecm-link-state, head e7a756cc7e, base 115aa032d6.

## Checked for duplicates (2026-12-28)

RenkuOS open PRs and issues, main, Haiku, air/OS. Nobody else changes usb_ecm. #2006 (xhci, transfers lost around a cancel) and #1954 are
related and merge cleanly with this branch; neither is needed. air/OS had the link state fix, the longer queue and the padding; the
commits credit it.

## Results

Test builds on hrev60072+4281 (built 2026-12-25), only xhci and usb_ecm replaced, loaded files proven by checksum.

- VM, x86_64 and x86_gcc2h, QEMU usb-net: full test passed on both (checksummed traffic, USB disk beside it, all ping sizes, down/up,
  replug, UHCI, OHCI).
- VM, repeated cancels during traffic (evidence/test-only-faults.diff), both architectures: passed. An earlier version of that test
  cancelled without the driver's locks and failed; the driver never does that.
- Adapter unplugged during Open(), x86_gcc2h: hung 3 of 3 with an earlier version, 0 of 3 now.
- Laptop, RTL8156, x86_64: sends 937-944, receives 805-869 Mbit/s with the final code (803-916 with an earlier build), 0 errors.
- Laptop, 106 real endpoint halts during 147 checksummed 100 MB copies each way: all right, also after down/up.

## Not tested yet

Cable out and in, start without a cable, adapter pulled during a transfer, USB-C port (all need hands on the machine). EHCI and
2.5 Gbit/s can't be tested here at the moment.

## Notes

- One x86_64 VM boot had no network: deadlock in the network stack on the virtio interface, fixed by #2238, no USB code involved.
- The "TRB ... was not found" lines while the adapter starts are the same with the stock driver.
