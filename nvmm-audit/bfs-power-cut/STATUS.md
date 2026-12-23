# BFS: power cut under an append + truncate load (full run log)

Moved from IN-PROGRESS.md on 2026-12-23; the short entry stays there.

CLAIMED by nvmm-audit (alan-be), no branch yet. Found in t273b (VM 108 x86_64, 4 GiB SATA scratch disk; stack main
41e3a916cf + #1495 + #1657 + #1772, bfs 558539d9 = no short-write fix): 4 writers append 64 KiB-1 MiB chunks, cut a
third off at random, sync now and then; qm stop after 20 s.
- Cut 1: mount warns "Could not find value in index size/last_modified" for inodes 524291 and 524293 (stale entries
  removed); then 10 x "ahci: ATA command 0x25 failed: status 0x41, error 0x04" on the scratch disk (READ DMA EXT
  aborted: QEMU does that past the end of the disk) -> a block run likely points outside the volume.
- Cuts 2-4: reading the files back (tr) -> "Disk corrupted... switch to read-only mode!" + "BFS panics!" (KDL).
- Not yet known: whether plain main does it, whether the fix changes it, which check fired (no bt: nobody at KDL).
Next: t275 = main / base / fix, power cuts, bt via qm sendkey at KDL, checkfs before reading; serial in nvmm-audit/.
- t275 (2026-12-22, same VM and load; md5 loaded): base, main (kernel 7f3c3d80, bfs 99c19667), base + #1718's 3 commits
  (bfs f91bd2eb), base + short-write fix: 4 cuts each, 16 in all: NOT reproduced. 0 KDL, checkfs -c 0 every cut, no old
  disk data in any file (0x02 fill never seen). Sub-page zero runs at the end of the written range in all variants (base 1,
  main 1, b1718 5, fix 1 of 16 files). The AHCI 0x25 aborts (360) and index warnings (28) also appear in t275, so they
  are routine after a cut, not a sign. Next: t276, 15 cuts each on base and main (3 fresh volumes x 5).
- t276 (2026-12-22): base 15 cuts (3 fresh volumes x 5), main 3 cuts: NOT reproduced (0 KDL, checkfs 0 every cut). So far 1
  corrupt series in 9 (about 1 in 40 cuts). Base vol 2 cut 4: two 8 KiB zero runs in the MIDDLE of a 3.4 MB file (zeros, not
  the 0x02 fill: data lost, not leaked; the parked ordered-data topic, not reopened). Main cut 4: the boot stall (see that
  entry). Next: t278, 40 cuts on base, KDL thread dump (Alt+SysRq+D) if a boot stalls.
- t278 (2026-12-22, base, 8 fresh volumes x 5 cuts; died with the PC reboot after 39 cuts): NOT reproduced (0 KDL,
  checkfs 0 every cut, no boot stall). Two cuts left OLD DISK DATA (the 0x02 fill) in a file: 64676 and 392917 bytes =
  the parked stale-data bug, recorded only. Tally: 1 corrupt series in 17 (t273b), about 1 in 80 cuts.
  Note: the scripts' ssh banner check (bash /dev/tcp) can come back empty while sshd answers; ping is the reliable part.
- t281 (2026-12-22 22:58-23:58, VM 108, base, 8 fresh volumes x 5 cuts = 40): NOT reproduced (0 KDL, 0 serial
  PANIC/ASSERT, 0 boot stalls, checkfs exit 0 40 of 40). Tally: 1 corrupt series in 25, about 1 in 120 cuts. VBox
  hunt (t279) did not run: the guest started headless is unreachable through the host firewall (needs the user).
- t283 (2026-12-23 00:47-02:07, VM 108, base, same load): REPRODUCED after 28 cuts (series 6, cut 3; tally 2 corrupt
  series in 31, about 1 in 130 cuts). Mount after the cut replayed nothing (log start = end), then the first read of
  w1 (tr) -> "invalid run(1515870810,23130,23130)" = 0x5A5A5A5A/0x5A5A = the test's own "Z" data, "BFS panics!", bt:
  Volume::ValidateBlockRun <- Inode::FindBlockRun <- bfs_get_file_map <- FileMap::_Cache <- vfs_read_pages <-
  Inode::ReadFileAt. Scratch image saved (Proxmox host, not in hf). Offline look at it: w1's indirect array run
  (9,18525,4) holds 4 blocks of "Z" file data; its last direct run is (9,18301,224), which ends exactly at 18525.
  Only w1 owns those blocks, and the bitmap marks 18525-18528 used and 18529+ free, so this is not a double
  allocation. Because the log was empty, the indirect block had already been written home. So file data was written
  over it AFTER that write (or the home write never happened). Likely: w1's direct run 11 was longer before a
  truncate, and the freed tail was reused as the indirect array; then a late data write went through a stale
  mapping, or a dirty page of the old tail was written back. Code read so far: bfs_get_file_map clips extents to
  round_up(size) (preallocation never mapped); FileMap::SetSize/_InvalidateAfter cut at the new size;
  block_cache_discard is cleared by get_writable_cached_block. No culprit found yet.
  Next: t284 (stock 3365, no install): the same load with unmount/mount instead of power cuts, 100 rounds, to see
  whether a cut is needed at all and whether stock has it.
  Mechanism (code, main 1de195b389): Inode::SetFileSize runs _ShrinkStream (frees the tail blocks) BEFORE
  file_cache_set_size/file_map_set_size, and VMCache::_FreePageRange does not wait for a page under writeback (it
  clears busy_io and lets the write finish to the old disk spot). Without #1718 ("no early block reuse",
  bfs-reset) the allocator hands the freed tail straight back (here as w1's indirect array), so a queued write of
  the old tail can land on it. bfs-reset: #1718 closes the reuse window until the freeing transaction's log write,
  but not a write that comes later still. Next: t285 = t283 load on #1718 r3 (kernel a0f9e269, bfs 1c46bc7d), 80
  cuts. Clean -> evidence for #1718 (window smaller, not proven gone). Corrupt -> separate late-write bug (mine).
- t284 (2026-12-23, VM 108, STOCK 3365, kernel ea0c935c bfs 8d4446d7, nothing installed): the same writers, with
  unmount/mount instead of power cuts, 20 fresh volumes x 5 rounds = 100: 0 KDL, checkfs exit 0 100/100, 0 bad bytes.
  Not conclusive at about 1 in 130, but no sign the corruption shows without a cut.
- Running: t285 (VM 108, #1718 r3, 80 cuts) and t286 (VBox, #1718 r3, 40 cuts, second hypervisor). t279's script
  never worked: its power-cut function was called cut(), which shadowed cut(1), so every "md5sum | cut" check
  power-cycled the VM (fixed as pcut in t286).
- t287 (2026-12-23, laptop XPS 15 9560 NVMe, stock 3365, 4 GiB image file on /boot, nothing installed): t284's
  unmount/mount load, 10 volumes x 5 = 50 rounds: 0 checkfs errors, 0 bad bytes, 0 hangs.
- t286 (2026-12-23 03:41-04:35, VBox RenkuOS-64, #1718 r3: kernel a0f9e269, bfs 1c46bc7d, md5 loaded; 8 fresh volumes
  x 5 = 40 VBox poweroffs): NOT reproduced: 0 KDL, checkfs exit 0 40/40, no "Disk corrupted", 0 boot stalls. Parked
  data-only effects still there (recorded only): sub-page zero runs in 17 file checks, and one cut (series 6, cut 1)
  left 350946 bytes of OLD DISK DATA (0x02 fill) in w1 = the parked stale-data bug, which #1718 does not address.
- t285 (2026-12-23 03:33-06:06, VM 108, #1718 r3, md5 loaded; 16 fresh volumes x 5 = 80 qm stop cuts): NOT
  reproduced: 0 KDL from BFS, checkfs exit 0 80/80, 0 serial PANIC/ASSERT. Data-only (parked): 25 file checks with
  sub-page zero runs, two cuts left old disk data (392929 and 1048289 bytes of the 0x02 fill). With t286: 120 r3
  cuts, 0 metadata corruption (base: 2 corrupt series in 31). One boot "stall" (series 4, cut 3): see the boot-stall entry.


- t289 (2026-12-23, ended 12:00, VM 108, STOCK 3365: kernel ea0c935c, bfs 8d4446d7, nothing installed; 16 fresh volumes x 5
  = 80 qm stop cuts, t283 load): NOT reproduced: 0 KDL from BFS, checkfs exit 0 80/80, 0 serial PANIC/ASSERT, no old
  disk data in any file. Data-only (parked): 36 sub-page zero runs. 2 network "stalls" (series 1 cut 1, series 6 cut 2),
  both the #1529 deadlock (consumer 153 holds the receive lock, SLAAC 157 holds the Interface lock). Rolled back,
  snapshot deleted. Tally on stock-family builds: base 2 corrupt series in 31; stock 0 in 16; #1718 r3 0 in 24.
