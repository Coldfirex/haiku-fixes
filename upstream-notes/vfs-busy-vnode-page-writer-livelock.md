# Open: VFS livelock -- page writers spin on a busy vnode (found 2026-12-08, stock kernel)

Repro: VM 109 (x86_gcc2, 2 CPUs), stock hrev60072_2027-1, 32-bit stress-ng 0.21.04:
`stress-ng --pipeherd 2 --hdd 2 --timeout 60s --verify` repeated; run 8 did not exit (killed at 100 s), run 9 hung the VM.
(The first version of the fifo reader fix triggered it on run 1 on VM 109 and VM 108: stuck readers kept files open.)

KDL (both captures): syslog floods "vnode 3:<ino> is busy!" for 2-3 inodes (hdd temp files); "page writer: default" and
"page writer: /dev/disk/scsi/0/0" both running; vnode undertaker, stress-ng, mkdir waiting on the same mutex 0x82960bd4.
The message is get_vnode(canWait = false) returning B_BUSY: the page writer retries a vnode that is busy (being removed),
while the remover presumably holds mutex 0x82960bd4 and waits on pages the writer cannot finish.
Possibly related to ticket 15585 (stalls). Treat as BFS/VFS work (heavy stress testing before any patch).
Evidence: t15585/fifofix/vm109-fixed-2-prev.txt, vm109-stock-9-prev.txt; holder capture: vnodestall109.sh.

2026-12-08 02:31-02:51 capture attempt: fresh snapshot of stock VM 109, pipeherd 2 + hdd 2 x20: no hang (all exited in 60 s).
Hangs so far came after a long run series (earlier runs leave hdd files / less free space?): stock 2 hangs (run 9 of a series
after other tests; mix), amended fifo fix 1 (run 9). Intermittent; holder of mutex 0x82960bd4 still unknown. Next time: start
from a part-full disk, keep KDL commands "mutex 0x82960bd4", "bt 8", "bt 51", "bt 15" ready (vnodestall109.sh).
