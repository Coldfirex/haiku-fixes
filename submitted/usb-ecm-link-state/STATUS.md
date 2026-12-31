# usb_ecm: real link state and gigabit speed

PR: https://github.com/RenkuOS/Source/pull/2393 (ready for review since 2026-12-29), branch usb-ecm-link-state, head d87ccb89b6 (ten commits, rebased on #2006 on 2026-12-30).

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

## Results of 6f16d45232 (2026-12-29; dcc6dc8c45 differs by one condition in Read() and Write())

The review found four faults, all fixed. The laptop run was repeated with it, see below.

- Full test, x86_64 and x86_gcc2h, on xHCI, UHCI and OHCI: passed.
- Forced cancels, both architectures: all checksums right, 1 or 2 ping sizes without an answer, as before the four fixes. 150 rounds
  on x86_gcc2h: no hang.
- Two programs reading at once on OHCI: the old driver failed 3 of 3, the new one 0 of 3.
- Three faults forced by test-only code, each run without and with its fix, on both architectures:
  - transfer arriving while the dequeue pointer can't be moved: never came back, now cancelled
  - unplugged during a multicast request: the request outlived Removed() 3 of 3, now 0 of 3
  - unplugged after the alternate interface was switched: adapter never came back and the VM lost its network (why is not known), now
    the driver leaks the device and the adapter works after a replug

## Laptop, Dell XPS 15 9560, RTL8156 (2026-12-29)

With 6f16d45232:

- 8 runs of 10 s each way on USB-A: sends 897-944, receives 763-831 Mbit/s, no errors or dropped packets.
- 356 forced halts during 193 checksummed 100 MB copies each way: all right, also after down/up.
- Cable out and in: reported within a second. Plugged in without a cable: link down, DHCP waits for the cable.
- Pulled during a two-way transfer: no crash, but the removal took 18 s (three 5 s request timeouts). Works after a replug.

With dcc6dc8c45 (Read() and Write() start no new clear_feature() once Removed() was called):

- 4 runs on USB-A: sends 920-942, receives 810-841 Mbit/s, no errors or dropped packets.
- Pulled during a two-way transfer: under 1 s, no timeouts. One try only. By reading, up to 15 s is still possible if requests are
  already waiting when Removed() is called.
- USB-C port: receives 365-392, sends 935-945 Mbit/s, with one run at 41. Cause not known.

VM, x86_64 and x86_gcc2h, loaded files proven by checksum (2026-12-29):

- Full test on xHCI, UHCI and OHCI passed on both: all checksums right, all 1473 ping sizes answered, 6 of 6 replugs during traffic, no
  crash. Two programs reading at once: 3 of 3 on xHCI and on OHCI.
- "join ff02::1 failed: Not a tty" in the syslog comes from boots with the stock driver only; it is the multicast fault fixed here.

EHCI and 2.5 Gbit/s can't be tested here at the moment.

## Review and last commit (2026-12-29, head 69eac6eb5c, nine commits)

- Kevin Adams approved dcc6dc8c45 (1/2). Their note about "unsuccessful command 13, error Parameter (17)" was right: the
  flags of the last removal were still set. Fixed in 69eac6eb5c, which dismissed the approval; asked for another look.
- One receive error per interface down: a canceled read. Left as it is.
- renkuos-code-reviewer on the new commit only: no faults in the code.
- VM 110, x86_64 and x86_gcc2h: full run passed. QEMU accepted the command before too.
- Laptop, build with extra log lines: 0 refused commands over plugging in and five times down and up; the four earlier logs
  of this branch have 3 to 19 each. evidence/laptop-usb-a.txt
- Repeated packets: lost in the adapter. evidence/tally.cpp reads its own counters. USB-A, four runs: 14158 to 17277 frames
  missed of about 750000; what it accepted reached the driver to within 4. Correction: the "queue empty" figures
  say little, the driver only hears of a finished read after the interrupt delay. The queue ran down to 0 in 76 of 85 samples. Another RenkuOS machine (broadcom_bce) on the same switch: 723 to 768 Mbit/s, 30 to 222 repeats.
- USB-C: receives 283 to 466, sends 891 to 943 Mbit/s, 0.6 to 1 % missed in the adapter. Cause found the same
  evening: the link TRBs of xhci, see "xhci: a jump per transfer" in IN-PROGRESS.md. evidence/laptop-usb-c.txt
- A driver for Realtek's own protocol is not needed for this.

## Rebased version (2026-12-30, d87ccb89b6)

- VM, x86_64 and x86_gcc2h: full run and forced recoveries passed.
- Laptop, USB-A, four runs: sends 936-942, receives 818-848 Mbit/s. No refused commands, no halted endpoints.
- Checksums, unplugging and USB-C were not repeated on the laptop.
- VM, x86_gcc2, idle adapter plugged in and unplugged: stock went wrong in 14 of 249 rounds, this version in 0 of 209. evidence/unplug-32bit.txt

## Separate, not in this PR, not claimed

- USB-C port of the laptop: an adapter plugged in while running is not noticed, the port's USB controller is missing from the PCI
  devices. It is there after a restart with the adapter plugged in.
- After the link comes up, the address takes about 75 s: the first DHCP requests get no answer, then a 60 s wait (the wait is fixed by #2441). Why there is no answer is not known.

## Notes

- One x86_64 VM boot had no network: deadlock in the network stack on the virtio interface, fixed by #2238, no USB code involved.
- The "TRB ... was not found" lines while the adapter starts are the same with the stock driver.
