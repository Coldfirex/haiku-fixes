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

2026-12-08 07:09 laptop (x86_64, 8 CPUs, NVMe boot + USB, haiku-all7 2027-18 = batch + mlock fix), lapwide3 random mix
round 82 `--signest 1 --branch 1 --switch 1 --msync 1 --pipeherd 1 --hdd 1`: stress-ng killed at 150 s, then ssh dead,
ping alive. KDL `threads` (3 photos): page writers for /dev/disk/nvme/0/raw and /dev/disk/usb/0/0 and the page scrubber
running; vnode undertaker, _input_server_event_loop_ and 3 stress-ng threads waiting on one heap mutex
0xffffffff8295bc28, a 4th stress-ng thread on an rwlock. Same shape as the VM 109 captures (on x86_64 and real hardware,
so not x86_gcc2-specific). No "is busy!" in the surviving syslog (rotated 07:05, warm reboot did not leave
previous_syslog). Holder still unknown; next capture: `mutex 0xffffffff8295bc28` then `bt <holder>` and `bt 31`.
