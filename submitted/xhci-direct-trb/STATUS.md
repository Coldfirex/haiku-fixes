# xhci: transfers of one TRB directly on the ring

PR: https://github.com/RenkuOS/Source/pull/2589 (DRAFT since 2026-12-31), branch xhci-direct-trb, head fd1cccb611, two commits on top of #2393 (d87ccb89b6). Owner usb-nic.

Merge after #2393.

## Checked for duplicates (2026-12-31)

RenkuOS open and merged PRs, issues, main, Haiku master, air/OS master: nobody changes this. #548 conflicts in xhci.cpp (and, with #2393's base, in the
usb bus manager). #1521, #2420 and #2525 merge without conflicts in xhci. Linux puts these TRBs directly on the ring.

## Done

- VM, x86_64 and x86_gcc2h, hrev60072+4859 (built 2026-12-29): normal use and forced recoveries passed on both, evidence/vm.txt. The tested code differs from
  the head in comments only. Without the first commit, added events for old transfers ended new ones on both.
- Laptop, x86_64, hrev60072+4281 (built 2026-12-25), USB-C stick: all data right in all runs. Same speed with and without the change when both read the same
  data, evidence/laptop-usb-c-stick.txt. A first comparison showed a gain, but each build had read data it had written itself.
- Review: renkuos-code-reviewer on Opus and a final /code-review, all notes handled.
- Laptop with the RTL8156B adapter, 2026-12-31, evidence/laptop-network-adapter.txt. USB-C: 825-865 Mbit/s received by TCP, 366-499 with #2393 alone.
  USB-A: 817-846, no clear difference. The head has the same code as the version tested, only the commit message changed.

## Open

- After #2393 is merged: rebase, check the build, and mark it ready.

An earlier test build, switched while running: ../usb-ecm-link-state/evidence/laptop-usb-c-direct.txt.
