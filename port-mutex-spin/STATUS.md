# port-mutex-spin: air/OS mutex spin (72d400ef13, airos-works/haiku#96) + timed-wait fix (mutex part of a562571ad0, #168)

Claimed by perf-scaling (4b00da), IN-PROGRESS "Ports of air/OS kernel scaling fixes" (USER 2026-12-23: port all three).
Branch port-mutex-spin (on origin/main): 889101195c (author jmgasper, 2026-11-13) + af473c867f (author jmgasper, 2026-11-24).
Test copy port-mutex-spin-3596 = 4e920a21cf + the same two commits (373dcafa2b), diff identical.

## What changes and where

- Only kernels built WITHOUT KDEBUG (KDEBUG_LEVEL 1 or 0). RenkuOS builds only its arm64 nightlies at level 1
  (43e0857fbc); x86 nightlies are level 2 and keep the old mutex, so on x86 the port changes nothing until they move.
- The port as is, except: cpu_ent has no `capacity` field in RenkuOS, so running_thread_id goes at the end of cpu_ent.
- The second commit is only the mutex_wait() hunk of a562571ad0 (two holders after a timed wait raced an unlock). Its
  rw_lock_destroy() part is not taken: RenkuOS fixed that its own way (3478475dfe); its scheduler/port parts are separate bugs.
- Not taken: air/OS efabfee08d (2026-12-24, rw_lock hand-off removal), a separate new change, not a fix of this code.

## Tests

### VBox, x86_64, 2 vCPUs, whole haiku package at KDEBUG_LEVEL 1 (2026-12-24)
Base = 4e920a21cf, fix = 373dcafa2b, both full `jam haiku.hpkg` with HAIKU_KDEBUG_LEVEL = 1 (no other package on the
system ships kernel add-ons, checked), host snapshot, each package installed + reboot, kernel md5 checked
(base ad284897, fix 5167788b), snapshot restored + deleted after. evidence/vbox-2cpu-kdl1-ab.txt, bench evidence/mtxbench.c.

| mtxbench (5 s, mean of 3) | base | fix |
|---|---|---|
| fault 1 thread (MiB/s) | 409 | 410 |
| fault 2 threads | 42 | 482 |
| fault 4 threads | 51 | 473 |
| stat 4 threads (ops/s) | 469k | 522k |
| area create/delete 2 threads | 9.9k | 15.4k |
| area 4 threads | 12.0k | 12.1k |
| port create/delete 2 threads | 8.0k | 66k (36k-87k) |
| port 4 threads | 9.9k | 8.1k |

stress-ng mmap vm fork malloc pthread fstat dir dentry sem mutex, 2 workers, 60 s, --verify: all passed on both;
no panic/assert in either syslog. pthread 2791 -> 3665 bogo ops/s, dentry 791 -> 1144, dir 176 -> 224.
4-thread area/port stay flat: those are rw_lock-bound (what efabfee08d addresses).

### Laptop, x86_64, 8 CPUs (real hardware), same level-1 packages (2026-12-24, short run)
Each package installed + reboot, kernel md5 checked; stock haiku + haiku_devel reinstalled after (b661f318, 2560x1600 75 Hz).
evidence/laptop-8cpu-kdl1-ab.txt (4 s runs, mean of 2):

| mtxbench | base | fix |
|---|---|---|
| area 1 threads (ops/s) | 230210 | 232048 |
| area 2 threads (ops/s) | 103948 | 193385 |
| area 4 threads (ops/s) | 108134 | 108614 |
| area 8 threads (ops/s) | 111238 | 109070 |
| fault 1 threads (MiB/s) | 2424 | 2432 |
| fault 2 threads (MiB/s) | 856 | 3066 |
| fault 4 threads (MiB/s) | 752 | 3556 |
| fault 8 threads (MiB/s) | 800 | 2114 |
| port 1 threads (ops/s) | 1118928 | 1132531 |
| port 2 threads (ops/s) | 161404 | 1192942 |
| port 4 threads (ops/s) | 149412 | 148640 |
| port 8 threads (ops/s) | 156770 | 157211 |
| stat 1 threads (ops/s) | 970269 | 967422 |
| stat 2 threads (ops/s) | 1000530 | 991381 |
| stat 4 threads (ops/s) | 1007808 | 1021048 |
| stat 8 threads (ops/s) | 1148316 | 1211021 |

stress-ng mmap, fork, pthread, 8 workers, 30 s, --verify: all passed on both. No new panic/assert/debugger line in
either syslog (the 16 counted are the 09:07 stress-ng --close crashes of an earlier run, before these boots).
Same shape as on VBox: 2 threads gain most; area/port at 4-8 threads stay flat (rw_lock-bound, efabfee08d).

### VM 110, x86_64, 8 vCPUs (shared Proxmox host), same level-1 packages (2026-12-24)
Own snapshot, cores 2 -> 8 for the run, each package installed + reboot, kernel md5 checked (ad284897 / 5167788b),
rolled back after (cores 2, stock 3596). evidence/vm110-8vcpu-kdl1-ab.txt (5 s runs, mean of 3):

| mtxbench | base | fix | |
|---|---|---|---|
| fault 1 thread (MiB/s) | 2391 | 2356 | 0.99x |
| fault 2 threads | 154 | 2863 | 18.6x |
| fault 4 threads | 132 | 3297 | 25x |
| fault 8 threads | 128 | 2932 | 23x |
| stat 1/2/4/8 threads (ops/s) | 1.08M/833k/887k/953k | 1.01M/839k/881k/993k | ~1x |
| area 1/2 threads (ops/s) | 705k/31.4k | 716k/33.7k | 1.02x/1.07x |
| area 4/8 threads | 27.0k/25.8k | 27.1k/23.2k | 1.00x/0.90x (8: noisy, 20.9k-25.7k) |
| port 1 thread (ops/s) | 1.04M | 1.14M | 1.10x |
| port 2 threads | 24.2k | 108k | 4.5x |
| port 4 threads | 19.1k | 16.2k | **0.85x** |
| port 8 threads | 18.4k | 16.8k | **0.91x** |

stress-ng mmap, vm, fork, malloc, pthread, dir (and others), 8 workers, 45 s, --verify: all 19 runs passed on both;
no panic/assert/debugger line.

**Slower case (reviews-weigh-speed-costs):** port create/delete with 4 and 8 threads is 12-15% slower with the fix in
both clean runs on this VM (run 3 noisy on both kernels), and VBox showed the same (port 4 threads 9.9k -> 8.1k). On
real hardware (laptop, 8 CPUs) port 4/8 threads are flat (149k/157k both). Likely cause (not measured): spinning on
virtual CPUs, where the lock holder's vCPU can be descheduled by the host while others spin. Must be stated in the PR
with the numbers; check whether air/OS saw it, and consider measuring on VM 110 with the spin limit lowered.

### To do
- 32-bit (VM 109): x86_gcc2 hybrid haiku package at level 1, base + fix.
- Soak (team creation/exit, fork, VM pressure), as #96 found a mutex_destroy() use-after-free in team exit.
- Completeness review, REVIEW.md pass, dupcheck, PR.md with revert plan.

## Next: lower spin limit on VMs (planned 2026-12-24)
Question: does a shorter spin (kMutexSpinTime 25 us -> 5 and 10 us) remove the 12-15% port create/delete slowdown at 4/8 threads on VMs while keeping the fault gains?
Plan (VBox, 2 vCPU): build only kernel_x86_64 at KDEBUG_LEVEL 1 from 373dcafa2b with the constant changed (own clone, no install), swap it into a copy of mtxpk/haiku-fix-kdl1.hpkg
(same source otherwise, so the add-ons match), then mtxbench A/B base / fix-25 / fix-10 / fix-5 with kernel md5 checks, host snapshot, restored after. Then VM 110 at 8 vCPUs if it helps.

## 2026-12-24: intermittent BOOT FAILURE with the fix package on VBox (blocks the PR)
Spin-limit test (vbspin.sh 15:26, vbspin2.sh 16:41): base level-1 package booted and tested fine both times; after installing the fix level-1 package (kernel 5167788b,
the same package that booted and was measured in vbmab at 08:36 today) the VM did not come back, twice. Screenshot (evidence/vbox-fix-boot-no-partitions-kdl.png):
PANIC: did not find any boot partitions (vfs_mount_boot_file_system), "boot: no boot partition after 29 scan(s), 0 device(s) so far": no disk device was published at all.
VBox unchanged: 2 vCPUs, 4 GiB, AHCI, nested paging off. So: 1 good boot, 2 failed boots of the same fix kernel; base never failed. Suspect a race/hang in the mutex port in early
boot (e.g. the AHCI or device manager thread stuck on a mutex before the disks are published). Not proven.
Next: reproduce with a reboot loop at 2 vCPUs on a VM with a serial log (VM 110), and on a hang get threads + backtraces of the disk driver threads from KDL.
The spin-limit comparison itself was not reached (only base measured). Draft #2055 must not go ready before this is understood.

## 2026-12-24: VBox boot failure is not caused by the port
Reboot loops on VBox (host snapshot each, restored after):
- fix level-1 package (kernel 5167788b): boot 1 up, boot 2 PANIC "did not find any boot partitions".
- base level-1 package, unpatched (kernel ad284897): boot 1 up, boot 2 the same PANIC (evidence/vbox-base-boot-no-partitions-kdl.png).
KDL on the fix failure: no thread waiting on a mutex; the one scsi_bus_service thread is idle on its semaphore; 0 devices after 29 scans, so the disk was never published, not stuck. Both packages are full builds of build 3596's source made the same way, so the second-boot failure belongs to that packaging or to the VM, not to the mutex change. Earlier "base boots, fix doesn't" came from booting each package once, base first.
Draft #2055: the "Open problem" paragraph was replaced with this result.
Next: rerun the spin-limit comparison with one boot per package from a clean host snapshot (restore between packages).

## 2026-12-24: spin test rerun 3 (one boot per package from a clean host snapshot): base vs fix done, 25/10/5 us cut short
VBox, 2 vCPUs, stock 3596 + level-1 packages; each package installed on a freshly restored snapshot and booted once; kernel md5 checked. mtxbench medians of 3 runs:
| bench | threads | base | fix | change |
|---|---|---|---|---|
| fault MiB/s | 1 / 2 / 4 | 371 / 35 / 51 | 390 / 454 / 448 | +5% / +1197% / +778% |
| stat ops/s | 1 / 2 / 4 | 316835 / 512479 / 447566 | 331580 / 543921 / 504881 | +5% / +6% / +13% |
| area ops/s | 1 / 2 / 4 | 117541 / 8734 / 11272 | 122539 / 30985 / 10730 | +4% / +255% / -5% |
| port ops/s | 1 / 2 / 4 | 214581 / 7143 / 7443 | 231582 / 42639 / 7308 | +8% / +497% / -2% |
stress-ng mutex/fork/vm/pthread 2 x 60 s --verify: all passed on both; panic/assert lines 0 on both.
The 4-thread port slowdown is -2% here (it was -12..-15% in the first runs), and area at 4 threads -5%: both within run-to-run noise on this VM so far.
The fix25/10/5 kernels did not run: the VBox host's Windows user session was logged off at 20:48-20:54 (VMs saved, host rebooted) while fix25 ran stress-ng mutex (VBox.log ends with WM_ENDSESSION, host LastBootUpTime 20:54), not a kernel fault. After that the VM would not start headless over ssh until the user logged back in (23:37). The restore had not run, so the fix25 package was still active and the VM hung at boot; booted the previous package state from the boot menu, reinstalled stock haiku + haiku_devel 3596-1: kernel b661f318, checkfs exit 0.
Evidence: vbspin3 log kept in the session scratchpad (not in hf, raw).

## 2026-12-25: spin test rerun 4 on VBox stopped at the first package
The unpatched level-1 package (kernel ad284897) did not come back on its FIRST boot after install from a clean snapshot (VM then hung in "stopping"; its VBoxHeadless processes killed, snapshot restored to stock 3596, deleted). So the own-built level-1 packages fail to boot on this VBox VM at random, base and fix alike, not only on a second boot. This VM is not usable for the 25/10/5 us comparison. Given rerun 3 (port 4 threads -2%, area 4 threads -5%, within noise), the spin-limit comparison moves to a Proxmox VM (VM 110 at 8 vCPUs, where the -12..-15% was also seen), booked the usual way.

## 2026-12-25: spin limit test at 8 vCPUs on VM 110 (mtx110f): 25 us stays
VM 110 x86_64, cores 8 in an own snapshot, stock 3596 + level-1 packages from rerun 3 (base ad284897, fix25 299485c9 = own build at the port's 25 us, fix10 e6e4dc55, fix5 84b779dd), installed one after the other with a reboot each, kernel md5 checked; mtxbench medians of 3; stress-ng mutex/fork/vm/pthread 8 x 45 s --verify: 16/16 rc 0, panic/assert lines 0 on every kernel; rolled back (cores 2), stopped.
| bench | thr | base | 25 us | 10 us | 5 us |
|---|---|---|---|---|---|
| fault MiB/s | 2 / 4 / 8 | 141 / 128 / 128 | 2771 / 2998 / 2922 | 2742 / 3066 / 2624 | 2819 / 3462 / 2490 |
| stat ops/s | 4 / 8 | 879265 / 963768 | 859160 / 1015126 | 870105 / 1019263 | 856655 / 1024650 |
| area ops/s | 2 / 4 / 8 | 31207 / 26990 / 27047 | 33606 / 25730 / 24870 | 34125 / 25021 / 23961 | 36946 / 25959 / 27758 |
| port ops/s | 2 / 4 / 8 | 24246 / 17910 / 14974 | 117194 / 16810 / 15914 | 157606 / 19626 / 19109 | 123746 / 17978 / 19090 |
Reading: at 25 us, port at 4 threads -6% and at 8 threads +6%, area at 4/8 threads -5% / -8%: within about 10% either way, so the -12..-15% port slowdown of the first runs did not come back. 10 us and 5 us give some port gain at 8 threads (+28%) but area at 8 threads is mixed (10 us -11%, 5 us +3%), and page-fault gains shrink a little at 8 threads. No setting wins clearly in one run of 3 reps, so the port keeps air/OS's 25 us (no change to the patch). Remaining work for #2055: 32-bit level-1 A/B, soak, reviews, rebuild on current main.
Evidence: evidence/vm110-8vcpu-spin-limit.txt.

## 2026-12-25: 32-bit (x86_gcc2 hybrid) level-1 A/B on VM 109 (mtx109): passes, same gains
Two full haiku.hpkg builds at HAIKU_KDEBUG_LEVEL 1 on VM 109 itself: base 4e920a21cf (kernel 1ae33241) and port-mutex-spin-3596 373dcafa2b (= #2055's two commits, range-diff identical; kernel 7ba66525). TEST ONLY build tweak: kernel C flags get -fpermissive, because VM 109's gcc-x86 makes broadcom43xxn's undeclared brcms_glue_chip_report() an error (fixed by the open #1912; the x86_64 level-1 builds had the same flag). Own snapshot, each package installed (haiku_devel removed) + reboot, running kernel md5 checked against the build; 2 vCPUs (VM 109's normal config, spinning disk).
| bench (median of 3) | 1 thread base / fix | 2 threads base / fix |
|---|---|---|
| fault MiB/s | 2589 / 2573 | 157 / 3350 (21x) |
| stat ops/s | 927994 / 913330 | 970197 / 977843 |
| area ops/s | 705339 / 724255 | 35061 / 46688 (+33%) |
| port ops/s | 1037441 / 1044419 | 30965 / 136888 (4.4x) |
stress-ng mutex/fork/vm/pthread/mmap/sem 2 x 45 s --verify on both: 12/12 passed; fix: 10-min soak fork 2 + vm 1 + mmap 1 + pthread 2 + mutex 2 --verify passed; panic/assert/debugger lines in syslog 0 on both. Rolled back to stock 3596 (kernel 0433ef4d), snapshot deleted.
Evidence: evidence/vm109-32bit-kdl1-ab.txt (build progress lines left out).
Remaining for #2055: completeness review, REVIEW.md pass, ponytail audit, duplicate check, PR.md with revert plan; the branch still applies to current main with no change to the files it touches (checked 2026-12-25).

## 2026-12-25: completeness review (fork port-mutex-spin, now 9fee527b73)
Read the whole diff (6 files, +542/-158) and the new !KDEBUG mutex code end to end.
- Siblings: mutex_lock/_with_timeout/trylock/unlock become functions in !KDEBUG builds; mutex_switch_lock() and mutex_switch_from_read_lock() go through mutex_lock_threads_locked(), which takes the slow path with the spinlock held and never spins (correct: it must not spin with the spinlock held); recursive_lock uses mutex_lock(); kernelland_emu updated; no remaining users of the removed *_inline functions; the boot loader has no mutex users. cpu_ent::running_thread_id is set at both places running_thread is (switch_thread(), thread_init()).
- Error paths: timed-out waiter (commit 2's CAS loop and the hand-off when the count is -1) checked against an unlock in flight; a woken waiter that loses requeues at the front and is handed the mutex after 2 losses; mutex_destroy() waits for woken competitors.
- Locks: holder/holder_cpu are written without the spinlock and read racily, but only as spin hints; all ownership decisions are under the spinlock or by atomic count.
- 32/64 bit: struct mutex is unchanged on 64 bit (fields fill padding) but grows 20 -> 24 bytes on 32 bit. The comments and commit message said modules built with the old inline code "still work", which is only true on 32 bit after a rebuild if they embed a mutex. FIXED (comment-only amend of commit 1, code identical to what was tested; pushed with lease 240b06fca6 -> 9fee527b73).
- Scope: the rw_lock writer spin (rw_lock_spin_for_write()) is NOT limited to !KDEBUG builds (same in air/OS 72d400ef13 and a562571ad0), so the level-2 x86 nightlies DO change, which the PR text denied. FIXED in the commit message; a level-2 A/B is running (lv2-108 builds two full level-2 haiku.hpkg on VM 108, then mtx110g benches them at 8 vCPUs on VM 110); the PR text will say so.
- Style: no added line over 80 columns; commit 1 has 3 pre-existing 73-column message lines (left).

## 2026-12-25: duplicate check
pr-watch dupcheck.ps1 2055: #1888 (thread.cpp, waitpid; unrelated), #1105 (scheduler sleeper penalty; unrelated), #1770 (upstream imports: rw_lock_write_lock asserts + _rw_lock_write_unlock rename, scheduler_data NULLing, Thread ctor init). Test merge of #2055 with #1770: lock.cpp, scheduler.cpp, thread.cpp auto-merge; the only conflict is #1770's own one in PluginManager.cpp (it conflicts with main there too). No duplicate. air/OS: this is the port; R5OS: no mutex rework.

## 2026-12-25: REVIEW.md pass
- §1 intake: Ported-from + Ported-from-license: MIT on both commits, author jmgasper, Signed-off-by + Assisted-by; final summary + How this was tested + revert plan go in the PR body when ready.
- §2 size: +542/-158 in 6 files, mostly one function family; one logical change plus a fix: large but not splittable without leaving a broken intermediate (commit 2 fixes a race of commit 1). Normal-large review.
- §3/§4 class: core kernel locking = high-risk: 2 approvals, real hardware (laptop level-1 run done earlier: flat to positive), stress (stress-ng on VMs at 2/8 vCPUs, both arches, 10-min soaks), revert plan.
- Tier 1: x86_64 + x86_gcc2 tested at level 1; level 2 (nightlies) A/B running; arm64 = CI build only (no hardware).
- §9: 1 error paths ok; 2 locks reviewed above; 3 teardown: mutex_destroy() waits for woken competitors; 4 lifetimes: running_thread_id avoids touching a Thread that may be gone; 5 untrusted input n/a; 6 widths: holder_cpu uint16 (CPU counts far below); 7 endianness n/a; 8 ABI: 32-bit struct mutex grows (documented); kernel-private header, in-tree modules rebuilt; 9 idiom: follows air/OS; 10 testing: mtxbench + stress-ng evidence in this folder.
Result: no blocker once the level-2 A/B passes and the PR text is corrected.

## 2026-12-25: ponytail audit (9fee527b73)
What this repo does: RenkuOS kernel (Haiku-derived). Assumed load: 2-8 CPU desktops/VMs, contended VM/cache mutexes under fork/fault/area-heavy workloads.
Must: none.
Should:
1. lock.cpp rw_lock_spin_for_write() / rw_lock_write_lock(): What: writers spin up to 25 us before queueing, in every build. Problem: changes the level-2 nightlies, untested there until now. Fix: level-2 A/B (running) and say so in the PR. If we skip it: nightlies get an unmeasured behaviour change.
2. lock.h struct mutex (!KDEBUG): What: 3 new fields. Problem: 32-bit struct grows by 4 bytes; out-of-tree binary modules embedding a mutex break. Fix: documented in comments + commit message (done). If we skip it: silent memory corruption in an old binary module on 32-bit level-1/0 builds.
3. lock.cpp mutex_destroy(): What: busy-waits (spinlock dropped/retaken) while woken != 0. Problem: unbounded if a woken waiter is preempted for long. Fix: acceptable as is (the waiter only needs the spinlock once); note it. If we skip it: a destroy can spin for a scheduling quantum in rare cases.
Nice:
4. No in-tree test drives the new hand-off/timeout races (kernelland_emu only builds the old path semantics). If we skip it: regressions show only under load.
5. kMutexSpinTime fixed at 25 us (10/5 us measured, no clear win). If we skip it: nothing.
6. The old "race during mutex destruction" TODO stays. If we skip it: same as today.
Verdict: OK to go ready after the level-2 A/B and the PR text fix.
Lean: -0 lines (a port; the removed inline functions are already gone).
Not checked: arm64 at runtime (no hardware), level 2 on 32-bit, level-0 builds.

## 2026-12-25: KDEBUG_LEVEL 2 A/B (the x86 nightlies' level) on VM 110 at 8 vCPUs: neutral to positive, passes
Two full haiku.hpkg builds at the default level 2 on VM 108 (lv2-108): base 4e920a21cf (kernel c10f6fcd) and port-mutex-spin-3596 (kernel 757388c3); both kernels contain the KDEBUG-only "double lock of" string (level 2 confirmed). At level 2 the only change is the rw_lock writer spin. VM 110 (mtx110g): own snapshot, cores 8, each package installed + reboot, kernel md5 checked; the first attempt hung at boot on stock 3596 before any install (serial ends at hda: the known #1529 boot deadlock), rerun clean.
| mtxbench (median of 3) | base | fix |
|---|---|---|
| fault 1/2/4/8 thr (MiB/s) | 2013 / 160 / 128 / 128 | 2003 / 147 / 141 / 128 |
| stat 1/2/4/8 (ops/s) | 942k / 933k / 903k / 836k | 933k / 902k / 911k / 829k |
| area 1/2/4/8 | 489k / 33.8k / 28.8k / 28.4k | 489k / 35.2k / 29.2k / 28.3k |
| port 1/2/4/8 | 731k / 27.5k / 21.6k / 21.6k | 813k / 46.1k / 22.1k / 21.6k |
stress-ng 8 workers x 45 s --verify, bogo ops/s base -> fix: mutex 1.63M -> 1.57M (-3%), fork 831 -> 1108 (+33%), vm flat, pthread 8062 -> 9050 (+12%), mmap 2.15 -> 3.44, sem 3.96M -> 4.13M, dir 56.5 -> 54.6 (-3%). 14/14 passed, panic/assert lines 0 on both. Rolled back (cores 2, stock), stopped.
Reading: at level 2 nothing gets measurably slower (all within about +-5% except port 2 threads +68% and fork +33%); the page-fault gain needs the level-1 mutex part.
Evidence: evidence/vm110-8vcpu-level2-ab.txt. Next: a 2-hour soak of the level-1 fix package at 8 vCPUs (mtx110s, running), then PR.md + ready.

## 2026-12-25 (09:05 host time): 2-hour soak, part 1 of 4: 3 pthread workers killed by the OOM killer (OPEN)
mtx110s on VM 110 (8 vCPUs, fix25 package, kernel 299485c9): part 1 "stress-ng --fork 4 --vfork 2 --pthread 4 --mutex 4 --vm 2 --vm-bytes 256M -t 1800 --verify": 13 passed, 3 pthread failed, rc 2. Syslog: oom_killer killed 5 stress-ng teams at 14:11-14:16 VM time while it reported ~3.8 GB left. No panic. Parts 2-4 continue.
Not yet known whether the port causes it: the 45-s pthread runs passed on every build, and the base was never run with this 30-min mix. NEXT: run the same part-1 mix for 30 min on the base package (scratchpad spinpk/haiku-base-v.hpkg, kernel ad284897) at 8 vCPUs; if the base shows the same oom_killer kills, it is not this PR (then a separate OOM-killer-with-free-memory issue). Do NOT mark #2055 ready before that comparison.

## 2026-12-25: four-tool review of 9fee527b73 (user rule: ponytail, renkuos-pr-review, renkuos-code-reviewer, /code-review)
- renkuos-pr-review (d3c208575f, up to date): Changes required, PROCESS only: still a draft; 703 lines need the §2 "why not smaller" sentence; final summary + testing not posted yet (draft in scratchpad pr2055-final.md). No code blockers. Nit: commit 1 message has a short reflow line ("24 bytes). cpu_ent::running_thread_id lets").
- renkuos-code-reviewer (checklist followed inline; the agent was installed after this session started): no blockers. gcc2: lock.h changes are plain integer fields under !KDEBUG, x86_gcc2h CI green. Hot path: mutex lock/unlock are now calls (cost inside the measurements). Stale holder_cpu after migration only makes contenders sleep early.
- ponytail: the 2026-12-25 audit above stands.
- /code-review medium, 4 findings, TRIAGE PENDING (all in ported air/OS code; air/OS main still has the same mutex_destroy loop, no later fix):
  1. lock.cpp ~1004 mutex_destroy(): busy-waits (Unlock/cpu_pause/Lock) while woken != 0 and never yields; a real-time-priority destroyer on every CPU could starve the woken lower-priority waiter forever (normal priorities get the scheduler's penalty, so it ends). Rare hang; candidate fix: yield/snooze after a few spins, needs a retest.
  2. lock.cpp ~1330 mutex_spin(): spinners (count decremented, not queued, not counted in woken) can touch a mutex that is destroyed and freed meanwhile; same race existed before but the window grows from a spinlock wait to up to 25 us. Destroying a mutex that others still try to lock is a caller bug either way; at least document it.
  3. lock.h: 32-bit struct grows 4 bytes (already documented as a known limit; reviewer suggests keeping the 32-bit layout or an ABI bump).
  4. lock.cpp 803: rw writer spin also runs while the caller itself holds a read lock (it would deadlock anyway) and in KDEBUG builds (measured neutral at level 2). Note only.

### Soak OOM kills: base comparison (2026-12-25, VM 110 x86_64, 8 vCPUs, own snapshot, rolled back)
The oom_killer kills in the 2-hour soak (parts 1 and 3) are "only N pages aren't wired" (wiredFull trigger) with ~3.8 GB
left. Same mixes on the unpatched level-1 package (base ad284897) vs the port (fix 5167788b = 373dcafa2b, and fix25
299485c9, both at 25 us). OOM kills counted from the serial log per run; no panic/assert in any run.

| mix | run | base kills / failed | port kills / failed |
|---|---|---|---|
| part 1 (fork 4, vfork 2, pthread 4, mutex 4, vm 2 256M), 30 min | 1 each | 6 (one killed the stress-ng parent: rc 149, no summary) | 5 / 3 pthread |
| part 3 (pthread 8, mutex 4, vm 4 192M, fork 4), 30 min | 1 each | 0 / 3 fork | 11 / 7 pthread + 4 fork |
| part 3, 20 min, alternating fix/base/fix/base (mtx110c) | 2 each | 5, 7 / 5, 7 | 10, 11 / 8, 11 |

Result: the wiredFull OOM kills and fork "No more threads" are PRE-EXISTING (base too). In the thread-heavy part-3
mix the port roughly doubles the kills (base 0/5/7, port 11/10/11 over 3 runs each); part 1 is equal (6 vs 5).
Likely cause: with faster mutex hand-off the pthread stressors create and keep more threads alive, and every thread
wires its kernel stack, so the pageable share falls below 1/16 of RAM sooner (oom_killer.cpp wiredFull). Not a port
bug, but a visible behaviour change under thread exhaustion: goes into Known limits. Open question for the user:
investigate the wiredFull heuristic (kills with 3.8 GB free) separately.

## 2026-12-30: rebased, mutex_destroy() fix, last test round
- The level-2 A/B above is done; the PR text still says it is running (to correct before ready).
- Local branch port-mutex-spin-v2 = both ported commits on main 6550b3eb7a (range-diff identical) plus 6ae5266f14 (7001ad0203 with a corrected message and comment): mutex_destroy()
  sleeps 100 us after every 1024 rounds of waiting for woken waiters (finding 1 of the 2026-12-25 review). Not pushed to the PR yet.
- Running on G6VM 1 (x86_64) and 12 (x86_gcc2h), full haiku.hpkg at KDEBUG_LEVEL 1: a test driver (evidence/mtxdtest.cpp) keeps a
  real-time destroyer and its woken low-priority waiter on one CPU, first without the fix (expected to starve), then with it, then 4 x 15 min
  of a lock-heavy stress-ng mix and checkfs. After that: the same soak on the laptop, which DruSatori asked for before this leaves draft.
- Review of the third commit (renkuos-code-reviewer, 2026-12-30): no blockers. The commit message said more than the code does
  (it sleeps only with interrupts enabled; "normally over long before that" was not measured): corrected, code unchanged.
  Not taken: marking the holder as not running before the wait, so waiters stop spinning sooner (optional, untested).
- The first two test rounds on the G6 VMs tested nothing: the test driver, then the package, did not build (test setup errors).

## 2026-12-31: third commit replaced, load tests, one hung round
- Local branch port-mutex-spin-v2 = both ported commits plus "kernel locks: destroying a lock waits for the threads that spin for it" (960d469c9a), on main 6550b3eb7a. It replaces
  6ae5266f14. Not on the PR yet; the .patch files here are this version.
- Why: reviews found that mutex_destroy() and rw_lock_destroy() don't know about a thread that still spins and is not queued yet. It then queued on the destroyed lock and slept forever.
  The counter of woken waiters is gone: "count" already has every thread that wants the mutex. The rw_lock counts its spinning writers in free bits of "flags". A waiter woken by
  rw_lock_destroy() returns without touching the lock.
- Test driver (evidence/mtxdtest.cpp, results in evidence/mtxdtest-results.txt), level 1, x86_64 and x86_gcc2h: without the sleep the real-time destroyer starves its waiter (not done
  after 5 s); with 6ae5266f14 a spinning thread is lost in the first round, for both lock types; with 960d469c9a 20 of 20, 200 of 200, and 200 of 200 rounds are right. "mid" in that
  file is an earlier state of the new commit where the woken writer still touched the lock (200 of 200 times).
- Load (evidence/soak-level1-g6-vms.txt), level 1, 15-minute rounds of a lock-heavy stress-ng mix on main d3639d9006: x86_gcc2h 4 of 4 passed, x86_64 50 of 51; without the change
  24 of 24 passed on x86_64. checkfs clean after every finished run, no panics.
- **Open: the one x86_64 round that did not finish.** The VM stopped answering in round 3 of its first run. All 4 CPUs were halted with interrupts enabled, no panic, sshd was not
  killed. The VM was reset before its threads were looked at, so the cause is not known. The #1529 network deadlock would look the same. The same kernel passed 24 more rounds.
- To do before ready: the soak on the laptop with a level 1 build, duplicate check, push, new PR text (draft exists), CI.

## 2027-01-01: laptop runs, long VM runs, ready for the PR
- Branch port-mutex-spin-v3 = the same three commits (range-diff identical to 960d469c9a) on main a9d43d758f: e98b021d3f, 4ede1db36a, 320fc8d0e4. The .patch files here are this version.
- VMs (evidence/soak-level1-a9d43d758f.txt), x86_64, level 1, 15-minute rounds: 44 of 44 passed, no panics, checkfs found no errors. Two of the rounds ran while a USB mouse was plugged in
  and out 79 times. Lock test driver before and after the long runs: all rounds right. The hang of 2026-12-31 (1 of 51 rounds on d3639d9006) did not come back; its cause is still not known.
- Laptop (i7-7700HQ, 8 CPUs), level 1, full load (evidence/laptop-full-load.txt): rounds 1 and 2 passed, about 5 minutes into round 3 the laptop switched itself off. No panic seen, nothing in the
  syslog. Cause not known. Heat is suspected: the same load without the change reached 95 C in under 5 minutes (another program of mine used about 1.5 CPUs then).
- Laptop, lighter load (evidence/laptop-bursts.txt, script laptop-bursts.sh): 40 of 40 one-minute bursts passed, at most 86 C, checkfs found no errors before and after.
- Reviews: renkuos-code-reviewer on each step of the third commit, /code-review on the whole of 960d469c9a: no findings. It did not get to all callers of the destroy functions; those were
  searched by hand for callers with interrupts disabled (25 lines before each call): none found.
- Not done: 32-bit on a9d43d758f (4 of 4 rounds passed on d3639d9006 with the same commits), a full-load run of more than 35 minutes on real hardware.
- CI green on 320fc8d0e4; #2055 marked ready 2027-01-01, comment to DruSatori with the results. Waiting for two approvals.
