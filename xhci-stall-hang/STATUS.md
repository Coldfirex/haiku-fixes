# XHCI: lost transfer after an endpoint stall hangs usb_disk I/O (full history)

Moved from IN-PROGRESS.md on 2026-12-23; the short entry stays there.

LAPTOP FREEZE 2026-12-19 ~18:55 (t175, the 12-01 repro conditions, USB disk healthy): NOT an XHCI stall. No xhci/usb_disk lines at all;
from the first seconds of stress-ng, "PageWriteWrapper: Failed to write page ...: General system error" (B_ERROR), ~10k distinct pages,
then "low resource pages: critical", then a black-screen freeze after ~1 h 50 min (power cycled 2026-12-20). Lead: pages beyond the
end of a file being truncated (trfs/iomix): FileMap::_Cache() returns B_ERROR past the cached map end, and PageWriteWrapper::Done()
requeues failed file pages, so they pin memory for good. Kernel was main (no page-writer-failed-writes). Next: reproduce on a VM
(trfs + iomix on a scratch disk, watch "Failed to write page" and free pages), then decide: drop pages past EOF, or fix the race.
Evidence: page-writer-failed-writes/evidence/t175-laptop-freeze-2026-12-19.txt.
UPDATE 2026-12-20: the "Failed to write page" lines are fixed by RenkuOS/Source#1757 (hf submitted/page-writer-truncated-transfer):
a write cut short by a truncate was counted as failed. They were not the freeze (memory stayed flat in b196). Freeze: page tables
never freed on munmap, fixed by #1756; t230 2026-12-21 ran the t175 load 2 h on #1756 with memory flat (stock froze at 66 min).

Seen 2026-12-01 on the laptop (XPS 15 9560) with the Seagate Backup Plus
Slim (0bc2:ab26) during fsync-heavy testing: "transfer error on slot 12
endpoint 3: Stall", "recovered halted endpoint 3", then "TRB 0x... was not
found in the endpoint!". The waiting I/O never completes: a process stays
blocked on the "usb_disk callback notify" semaphore (1 h+, unkillable),
and the volume cannot be unmounted. 19 such errors in one syslog. Probably
in the xhci stall/halt recovery (the TD is dropped or not completed).
Evidence: laptop ~/t15585/evidence-usb-xhci-hang.txt.
Repro attempt 2026-12-04: fsstall loop plus a 2 GB dd write loop on
/fstest (stock bfs), then extended to 9 h overnight: 12 h in all, 0 XHCI
errors, no stall. Same physical port as 12-01 (hub 2 port 17,
SuperSpeed). So the fsstall + dd load alone does not trigger it; 12-01
also had the fsync patch and more concurrent fsync-heavy I/O. Not
reproduced; left open.
Re-read 2026-12-18 (code on main 76688df9fd, evidence file): the Stall /
"recovered halted endpoint" / "TRB not found" lines all came at plug-in,
during partition identify (iso9660/bfs probes), and every one recovered:
the volume mounted right after. None is near the 07:14 hang, so they are
not shown to be its cause (the "not found" is probably the stalled TD's
Event Data TRB event arriving after the TD was completed: harmless). All
usb_disk notify waits time out after 10 s (also in the 2026-11-30 tree) and
its retries are bounded (3-8), so a single lost transfer cannot block for
1 h; the hang needs a loop above usb_disk or a wait elsewhere. Next: a
repro on the laptop (3092) with the fsync-heavy load, capturing every
thread's state and syslog at the moment of the stall. Owner: PR watcher
session (claimed 2026-12-18 in COORDINATION.md).
Repro 2026-12-18 19:45-23:46 on the laptop (stock 3092, same Seagate disk,
scratch BFS /fstest): fsstall + 2 GB dd loop + stress-ng hdd with fsync,
4 h, never restarted: 0 stalls (dd 217, hdd 120, fsstall 65 rounds; longest
single fs op 2.9 s), checkfs clean after. The syslog has 12 "TRB ... was not
found in the endpoint (slot 5 endpoint 3: Stopped (length invalid))" lines,
each after "transfer error ...: Stall" and "recovered halted endpoint 3",
but all at plug-in during partition identify, before the volume mounted,
and none during the 4 h load. That fits the 12-18 re-read: the completion
code is Stopped (length invalid), the stop event for the stalled TD after
recovery, not a lost transfer. Not reproduced again; the next try needs the
12-01 conditions (the fsync patch plus several fsync-heavy writers).
Owner since 2026-12-19: nvmm-audit (alan-be), handed over by the PR watcher.
Repro x244 2026-12-21 22:22 to 12-22 02:22 on the laptop (stock 3365, same Seagate disk, /fstest): closer to
12-01: stress-ng hdd 4 with fsync, 2 dd conv=fsync loops and fsstall at once, a probe every 30 s with a
thread capture after 120 s. 0 stalls (longest probe 16 s; fsstall 692850 rounds, dd 599 each), 0 xhci lines,
0 TRB not found, 0 PANIC, stress-ng failed 0. Not reproduced on 3365 either. Left open: 12-01 also had the
old fsync patch, which is not in any tree now; no further repro planned unless the hang is seen again.

