
## 32-bit soak, 2026-12-16

VM 109 (x86_gcc2), this patch together with the other page writer and vnode patches and the
#1448 set, on build 2914, installed over nightly 2732 (kernel c38b64c3, bfs 2d8da6b7, proven loaded).
6 x 300 s on two disks: 572 copies, 0 bad, same after remount, no hang, 0 panics, 0 "failed to
write" lines, 540447 "is busy!" lines on the serial port. One revio stopped on the full 4 GB disk.
Output: page-writer-failed-writes/evidence/soak-all-109-x86.out
