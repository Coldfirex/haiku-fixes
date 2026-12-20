# FAT: stress-ng --revio fails "ftruncate failed ... No space left on device" on a fresh 4 GiB FAT32 volume

Status: OPEN, found 2026-12-19; space of removed files is held (free-space samples below), cause not proven.

## Found by
Full FAT soak (fatsoak-remote.sh) on VM 109 x86 gcc2, stack main 1bc93cc89c + #1615 + #1657 + block cache v2 + FAT fixes + #1686
(without #1592; the run later hung on the bug #1592 fixes). Phase revio (stress-ng --revio 2, 600 s), fresh mkfs FAT32 4.0 GiB:
    stress-ng: fail: [449] revio: ftruncate failed, errno=-2147459065 (No space left on device)
both instances failed; again one instance in the next phase (filerace + revio 1). /boot (BFS) passed both. Evidence: the soak log in
submitted/block-cache-failed-read/evidence/hang-without-fix-109-2026-12-19-soak.txt.
stress-revio.c (0.21.04): revio_bytes = 1 GB / instances = 512 MiB per instance; each loop ftruncate()s its file to that size
(line 401), writes it backwards, then starts over. Two instances need 1 GiB of a 4 GiB volume: ENOSPC should not happen.

## Ideas to check
- FAT cannot keep holes: ftruncate up allocates (and zeroes) all clusters. Does a failed or interrupted extend leave clusters
  allocated without a file (lost chains), so free space shrinks each loop? checkfs/fsck_msdosfs after the phase.
- pm_freeclustercount vs. the real free count (FSInfo) after the phase.
- Same on x86_64, and on stock / main without the stack (to know if it is pre-existing).
- POSIX allows ENOSPC for ftruncate on a file system without holes only if the space is really not there.

## Also seen in that run (not FAT): BFS "Oh no, value N not found in fragments of node 59392..., inode 6757" on /boot
(serial log, before the hang; bfs-fragments-messages-109.txt). checkfs -c /boot exit 0 before the soak. To look at with the BFS items.

## x86_64 and free-space samples (2026-12-19)
- x86_64 (VM 108, the same FAT stack + #1592, with and without vfs-notifier-vnode-free): revio passed on FAT in all three
  phases that run it, both builds. So far only 32-bit fails.
- 32-bit again (VM 109, stack nfn-fix, soak script now samples `df` of the FAT volume every 10 s; 4 KiB blocks,
  1046526 total). Phase revio (2 instances x 512 MiB): free blocks start 1046522, minimum 121400, last sample 751609;
  one instance failed with the same ENOSPC. Next phase (filerace + revio 1): first sample 751609 free, minimum
  235477, failed the same way. (The first sample of a phase comes after its revio has already ftruncated 512 MiB,
  so it does not show what was left from the phase before; see the second run below.)
  At the minimum about 3.5 GiB was in use, while the stressors need 1 GiB plus 128 MiB of copies. So space of removed
  files is held for a while after the files are
  closed and removed: revio opens, unlinks, ftruncates to 512 MiB, writes, closes, and starts again, so each round
  leaves another 512 MiB until it is freed.
  The run then hung on the BFS journal circle of #1593 (vfs-notifier-vnode-free/STATUS.md), so the soak log ends there.
  After the reset the FAT volume showed 2 free blocks with 128 MiB of files: clusters of files removed while open
  stay allocated after a crash (FAT keeps no orphan list), or FSInfo was stale; not told apart.
- Likely cause (to prove): the clusters are freed in dosfs_remove_vnode() when the last reference goes. Who keeps the
  reference after close()? Candidates: page writes in flight (fat io keeps a reference until the request is finished),
  so the page writer keeps writing back dirty pages of a removed file to a slow disk before the space comes back;
  the vnode undertaker queue (with vfs-notifier-vnode-free). The 32-bit VM has the spinning disk, so its write-back
  is slower: fits "32-bit only". Run without vfs-notifier-vnode-free on 32-bit had it too (first run), so not caused by it.
- Next: on VM 109, a revio-only loop on FAT with `vnode` / page-writer counters (KDL `vnodes`, `cache` of the removed
  node) while free space is low; same on BFS for comparison (BFS passed: does it reuse space at once?). Check whether
  #1657's discard of a removed node's pages runs for these files (they are removed while open, so the discard happens
  only at the last put).

## Second 32-bit run, with #1593 (2026-12-19, VM 109, stack nfp-fix = nfn-fix + #1593)
FAT free blocks per phase (start / minimum / last sample; 1046526 total, 4 KiB blocks; the 4 copies hold 32768):
| phase | start | min | last | FAT result |
|---|---|---|---|---|
| revio (2 x 512 MiB) | 1046522 | 120824 | 1013754 | both instances ENOSPC |
| filerace + revio 1 | 751606 | 212042 | 686545 | revio ENOSPC, filerace passed |
| hdd | 1013754 | 687336 | 966808 | passed |
| meta | 1013715 | 1012028 | 1013358 | passed |
| mmapmix | 1013754 | 942217 | 1013754 | passed |
So the space comes back when a phase ends (hdd, meta and mmapmix start at 1013754 = everything but the copies): no
lasting leak. It is held only while revio runs, up to about 3.5 GiB for 1 GiB of live files. Correction to the first
run above: "1 GiB still in use after the phase" was the next phase's own revio file, not a leftover.

## Likely mechanism: one vnode undertaker for all volumes (read 2026-12-19)
Since bc46fb3e9a (Augustin Cavalier, 2026-08-06, "Institute a vnode undertaker", in Haiku and RenkuOS main), the last
put_vnode() of a removed node that does not come from a file system (close() of an unlinked file: put_fd ->
dec_vnode_ref_count(vnode, false, false)) queues the node; the single "vnode undertaker" thread frees the queued nodes
one after the other (free_vnode -> FS remove_vnode -> FAT detrunc(0) frees the clusters). revio unlinks its file while
open, so every round's 512 MiB comes back only when the undertaker gets to it. In the soak, /boot (BFS) runs the same
stressors at the same time, and the undertaker's BFS frees wait for the BFS journal (seen in the KDL output of
vfs-notifier-vnode-free/evidence/hang-without-1593-109-x86-2026-12-19.txt: undertaker in bfs_remove_vnode ->
Transaction::Start). On the spinning 32-bit VM those waits are long, so FAT nodes queue behind BFS nodes and their space
stays allocated: fits "held only while revio runs", "comes back after the phase", "32-bit (slow disk) only", and the
FAT "get_vnode: busy" lines (busy = queued for the undertaker). Not caused by vfs-notifier-vnode-free (first 32-bit run
was without it), though that change queues more nodes the same way.
Linux frees an unlinked inode in the last iput() of the closing task (deferred only from interrupt/kthread context);
FreeBSD in vput() -> VOP_INACTIVE() of the caller. POSIX unlink(): the space is freed "when the last link is removed
and no process has the file open" (no deferral promised, none forbidden).
Test to prove it (VM 109): revio 2 on FAT alone for 10 min (no /boot load), then the same with revio 2 on /boot at the
same time; FAT free-space samples and ENOSPC count; KDL `vnode_undertaker`-queue length not available, so sample the
undertaker's state with KDL `thread 16` a few times. Expected: no ENOSPC alone, ENOSPC with /boot load.
Fix ideas (after the proof): free removed nodes of a volume in the closing thread when it holds no FS lock (as before
bc46fb3e9a, only for removed nodes), or one undertaker per mount, or let a waiter for space in FAT (extendfile ENOSPC)
wait for the queued frees of its volume first.

## Undertaker test, stock 32-bit (2026-12-19, VM 109, kernel_x86 5106ec28, bfs aa58bc87, no FAT changes)
4 GiB FAT scratch disk (1046526 blocks), 10 min per phase, FAT free blocks and the undertaker thread sampled every
10 s.
- fat-alone (revio 2 on FAT only): no ENOSPC. Free blocks start 1046522, minimum 784376 (= the two live 512 MiB
  files, nothing more), back to 1046522 right after the phase. One instance failed at the very end with "ftruncate
  failed, errno ... (Interrupted system call)": stress-ng's end-of-run signal interrupting ftruncate, not a space
  problem. The undertaker (thread 16) stayed in "wait" but used 60-90 ms of kernel time per second (5326 -> 41031 ms
  over the phase): it frees each round's file at once when no other volume holds it up.
- fat-and-boot (revio 2 on FAT + revio 2 on /boot): the stock kernel hung within 60 s (last sample 50 s into the
  phase; FAT free still 784376). ssh stopped answering, ping still worked, no disk I/O for 20 s, one vCPU polling the
  serial port with interrupts off (kernel debug output; no serial device on the stock VM). The previous-session syslog
  after a warm reset was 1 MiB of nothing but "vnode 7:50332549 is busy!" / "vnode 3:9469309 is busy!": two nodes
  stuck busy (being freed) forever, one on each volume. No thread list (no serial log on the stock setup). checkfs -c
  /boot after the reset: exit 0, 0 not allocated, 0 already set, 1060454 blocks could be freed.
So half of the expectation holds: FAT alone never runs short. The other half (ENOSPC only with /boot load) could not be
measured on stock because the stock kernel deadlocks first; this load is a 1-minute reproduction of the 32-bit hang
that took the full soak about 15 minutes (see vfs-notifier-vnode-free and page-writer-unwritable-rest). Next: the same
two phases with a serial log on stock (thread list of the hang) and on the stack with #1593 + vfs-notifier-vnode-free,
where the fat-and-boot phase can finish and show the ENOSPC count.

## With /boot load, on the fixed stack, 2026-12-19 (VM 109, nfp-fix, 2 runs; vfs-notifier-vnode-free evidence)
| run | FAT alone | FAT + /boot |
|---|---|---|
| stock 16:05 | no ENOSPC | stock hung/panicked (block-cache-unused-write-assert) |
| stock 18:28 | - | stock panicked at once |
| nfp-fix 18:39 | no ENOSPC | no ENOSPC |
| nfp-fix 19:04 | no ENOSPC | both FAT instances ENOSPC (ftruncate), /boot instances passed |
In every FAT-alone phase one instance failed only at the very end with ftruncate EINTR (stress-ng's stop signal).
10-s free-space samples never went below 653304 blocks, so the ENOSPC dip is shorter than 10 s. So: ENOSPC 0 of 3
alone, 1 of 2 with /boot load. That fits the undertaker mechanism but does not prove it. Next: sample every second
and read the undertaker's queue (KDL) when ftruncate fails; more runs.

## 1 s samples, 2026-12-20 05:51-06:38 (VM 109, x86_gcc2, main + #1593 + #1615 + block cache v3, 2 runs)
ut1-remote.sh: undertaker-remote.sh with 1 s samples, plus the KiB in live files under stress-ng's dir (du).
- du is 0-12 KiB all the time: revio unlinks each file while it is open, so all of its space is in files that are
  already removed. Each instance writes one 512 MiB file at a time (1 GiB split over 2 instances).
- FAT alone: used space never above 1.5 GiB (min free 653304; 784376 = the two live files). No ENOSPC.
- FAT + /boot, run 2: used space climbed in 512 MiB steps to 2.5 GiB (06:27:27) = five 512 MiB files while only two
  can be open, i.e. three closed, removed files not freed yet. The sampler then stalled for 25 s, both FAT
  instances failed with ENOSPC (ftruncate), and right after that the FAT disk was empty again. Run 1 peaked at
  3.1 GiB used (min free 260088) and passed; /boot passed every time. checkfs -c /boot exit 0 before each run.
Cause: the last close() of a removed file only queues its vnode for the vnode undertaker (bc46fb3e9a, from
Haiku, Aug 2026); the blocks are freed when the undertaker gets to it. It is one thread for all volumes, and with
/boot under load it waits in bfs_remove_vnode() for the BFS journal, so FAT's frees wait behind BFS's. Linux and
the BSDs free an unlinked inode on its last close in the closing thread.
Fix written: vfs-close-free-removed/ (free directly on the last userland close()). A/B queued on VM 109 (ufx.sh,
3 runs each). evidence/ut1-1s-samples-109-x86-2026-12-20.txt
