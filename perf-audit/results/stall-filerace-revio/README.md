# stress-ng filerace / revio "stalls" on VM 108 (t15585 lead)

Lead from nvmm-audit, 2026-12-14: `stress-ng --filerace 2` or `--revio 2`
(30 s, --verify, temp path on /boot/home) makes the VM unreachable.

Round 1, 2026-12-14, VM 108 stock: RenkuOS nightly built 2026-12-06
(`uname`: hrev60072+2027, a build number; package revision 1; kernel
6cfb55b9). Fresh boot per stressor, KDL entered with Proxmox sendkey
(alt-sysrq-d), commands typed, VM reset, `previous_syslog` read.

## filerace: kernel panic, already fixed

NULL dereference in `PageWriteTransfer::Schedule()` (fCache == NULL,
rdi = 0) from fsync -> `VMCache::WriteModified()` ->
`vm_page_write_modified_page_range()`, after a flood of
`bfs: Could not find value in index "size"/"last_modified"`.
This is the bug fixed by #996 (atomozero, 85c27c4f69, merged
2026-12-07): the VM's nightly is older. The "stall" was the VM sitting
in KDL (CPU 100 %, no ping). See filerace-panic-kdl.txt.
The index messages are a separate question (BFS index update for a
file whose size/mtime entry is missing) - open.

## revio: livelock in the page writers

Both CPUs run page writer threads ("page writer: default" and
"page writer: /dev/disk/scsi/0/0", priority 11) in
`ModifiedPageQueue::_PageWriter()` -> `IsOverQuota()`; the log floods
with `vnode 3:2163750 is busy!`; two stress-ng processes and the vnode
undertaker wait on one mutex; ping works, ssh does not. CPU 100 % for
5+ min. See revio-livelock-kdl.txt.

Same as air/OS issue #146, fixed there by 8e4cf38eac ("a page writer
that can write nothing rests, and its quota no longer waits for such
pages", jmgasper, 2026-11-24) and 12c3b12979 (follow-up). The writer
cannot reference a vnode being freed, re-scans the queue at once
(no back-off when it collects 0 pages and someone waits for the quota),
and the removal needs the BFS journal that a writer waiting for the
quota holds. Haiku master has the same loop. R5OS: not ported (#5457
lists 8e4cf38/12c3b12 as depending on air/OS's page writer runs; its
#5481 ported the runs today). RenkuOS: no PR. Main still has the loop
shape (#960 only changes the empty-queue case).

Round 2 (running): laptop package built 2026-12-08 (f3139561f5, has
#960 and #996) installed on VM 108 under a snapshot, same stressors.
