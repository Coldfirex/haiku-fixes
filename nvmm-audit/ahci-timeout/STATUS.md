# One disk timeout: all later I/O fails, freed memory is overwritten (full history)

Moved from IN-PROGRESS.md on 2026-12-23; the short entry stays there.


Seen 2026-12-16 on stock nightly 2732 (x86_gcc2, AHCI boot disk), provoked by
the test itself: the VM sat in the kernel debugger for minutes during a
`checkfs -c /boot` read. After `co`:

1. `ahci: ExecuteAtaRequest port 0: device timeout`, abort of command 0x25.
2. Every later read and write failed ("could not read block 24922: bytesRead:
   0, error: No error", "PageWriteWrapper: Failed to write page"), although
   PortReset() had reported the link up again.
3. `PANIC: ASSERT FAILED Slab.cpp:1351 *(uint32*)object == 0xdeadbeef`, twice,
   for objects of "block cache buffers": something wrote to a freed buffer.

Two questions, cause of both unknown:
- Why does I/O not recover? A real disk that is slow once (spin-up, bad
  sector) could take the system down the same way. Also "No error" with 0
  bytes read is a wrong status.
- Who writes to the freed buffer? PortReset() stops the port before the
  request is aborted, so late DMA is not the obvious answer; the block cache's
  read error path is the other candidate.

To reproduce without the debugger: pause the disk in QEMU, or a blkdebug /
throttled drive, for more than the driver's 20 s timeout.
Log: perf-audit/results/disk-timeout-109/serial.txt
2026-12-17 (perf-scaling): script fuzz/ahci-timeout test in S1/ahcito.sh. First run did nothing: qom-set of
`x-bps-total` does not change a Proxmox throttle group (read-back 0); next run sets `limits` as JSON
and aborts unless the read-back matches. Run it on stock, then with #1592 (block cache unmarks
busy_reading before checking the read result): that may be the freed-buffer writer.
2026-12-18 VM 108 (x86_64, SSD, stock 2732, non-boot SATA disk): `limits` JSON works; with raw-device
reads and a sync writer, a 60 s throttle to 512 B/s gave 4 "device timeout" + abort of 0x25, and I/O
recovered fully (8 files md5 OK, new write, unmount), no panic. Not reproduced there; next: VM 109
(x86 gcc2, the original case) with a 300 s stall.
300 s stall on VM 108, twice: 16 timeouts (4 reads 0x25, 12 writes 0x35), one dd read and 12 page writes
failed with "Device timeout"; afterwards all reads OK, a new 8 MiB file written and read back the same,
unmount OK (a first "busy" was the test's own writer still running). x86_64 recovers. VM 109 next.
Owner since 2026-12-19: nvmm-audit (handed over by perf-scaling, part of their disk/USB hang work). Script: perf-scaling S1/ahcito.sh.
2026-12-21 t238 VM 109 (x86_gcc2, stock 3092), 300 s at 512 B/s: 16 device timeouts (8 aborts each of 0x25 reads and 0x35 writes, port
reset after each), 2 dd reads failed "Device timeout", sync: "device 8 couldn't sync"; afterwards all 8 files md5 OK, new 8 MiB file written
and read back the same, unmount at once; 0 PANIC/ASSERT/deadbeef in the serial log. 32-bit recovers too: a slow disk does not
reproduce the 12-16 failure. What differed then: the whole VM sat in KDL for minutes during a checkfs read, then `co`. Next:
that literally (Alt+SysRq+D during checkfs -c on the scratch disk, a few minutes, co). Evidence: nvmm-audit/ahci-timeout/.
2026-12-21 t239 VM 109 stock 3092: KDL held 180 s and 300 s during checkfs -c + raw reads on the sata0 scratch disk, then co: one device
timeout (abort 0x25) after co in round A, then all fine: checkfs exit 0 (0/0/0), 8 files md5 OK, new write reads back, unmount; 0
PANIC/ASSERT/deadbeef in the serial log. NOT reproduced on 3092. Left from 12-16: base 2732 (since then #1757/#1758 and others in
main, not in 3092 though) and the BOOT disk (checkfs -c /boot). Low priority now; next try, if any: the same on /boot of a 2732 VM
image. Evidence: nvmm-audit/ahci-timeout/t239-*.

