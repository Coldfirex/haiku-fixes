# usb_ecm: real link state and gigabit speed

Draft PR: https://github.com/RenkuOS/Source/pull/2393, branch usb-ecm-link-state, head 6f16d45232, base 115aa032d6.

## Checked for duplicates (2026-12-28)

RenkuOS open PRs and issues, main, Haiku, air/OS. Nobody else changes usb_ecm. #1954 and #1553 merge
cleanly with this branch. #2006 (xhci, transfers lost around a cancel) conflicts in RecoverEndpoint(), #548 (transfers ended before an
alternate interface is switched) in _LinkDescriptorForPipe(); both changes have to be kept there. The PR says when #2006 should go first. air/OS had the link state fix, the longer queue and the padding; the
commits credit it.

## Results of the first version (e7a756cc7e)

Test builds on hrev60072+4281 (built 2026-12-25), only xhci and usb_ecm replaced, loaded files proven by checksum.

- VM, x86_64 and x86_gcc2h, QEMU usb-net: full test passed on both (checksummed traffic, USB disk beside it, all ping sizes, down/up,
  replug, UHCI, OHCI).
- VM, repeated cancels during traffic (evidence/test-only-faults.diff), both architectures: passed. An earlier version of that test
  cancelled without the driver's locks and failed; the driver never does that.
- Adapter unplugged during Open(), x86_gcc2h: hung 3 of 3 with an earlier version, 0 of 3 now.
- Laptop, RTL8156, x86_64: sends 937-944, receives 805-869 Mbit/s with the final code (803-916 with an earlier build), 0 errors.
- Laptop, 106 real endpoint halts during 147 checksummed 100 MB copies each way: all right, also after down/up.

## Results of the current version (6f16d45232, 2026-12-29)

The review found four faults, all fixed. VM only so far, the laptop run has to be repeated.

- Full test, x86_64 and x86_gcc2h, on xHCI, UHCI and OHCI: passed.
- Forced cancels, both architectures: all checksums right, 1 or 2 ping sizes without an answer, as before the four fixes. 150 rounds
  on x86_gcc2h: no hang.
- Two programs reading at once on OHCI: the old driver failed 3 of 3, the new one 0 of 3.
- Three faults forced by test-only code, each run without and with its fix, on both architectures:
  - transfer arriving while the dequeue pointer can't be moved: never came back, now cancelled
  - unplugged during a multicast request: the request outlived Removed() 3 of 3, now 0 of 3
  - unplugged after the alternate interface was switched: adapter never came back and the VM lost its network (why is not known), now
    the driver leaks the device and the adapter works after a replug

## Not tested yet

The current version on the laptop. Cable out and in, start without a cable, adapter pulled during a transfer, USB-C port (all need hands on the machine). EHCI and
2.5 Gbit/s can't be tested here at the moment.

## Notes

- One x86_64 VM boot had no network: deadlock in the network stack on the virtio interface, fixed by #2238, no USB code involved.
- The "TRB ... was not found" lines while the adapter starts are the same with the stock driver.
