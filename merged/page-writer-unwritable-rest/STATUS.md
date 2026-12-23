
## 12-minute reproduction on main, 2026-12-19 (VM 109, x86_gcc2)
main 5e6e94a9e7 + block cache v2 (block-cache-unused-write-assert; without it main panics first, at 1 min), load revio 2
on a FAT scratch disk + revio 2 on /boot (fat-revio-enospc/undertaker-remote.sh): 2 of 2 runs stopped after 11 and 12 min
in this PR's circle (journal holder in WaitIfOverQuota via ftruncate -> FillGapWithZeros, undertaker in bfs_remove_vnode,
page writer looping on the busy node). With this PR in the stack the same load ran 2 x 20 min clean.
Evidence: submitted/block-cache-unused-write-assert/evidence/ab-main-v2-revio-fat-boot-109-x86-2026-12-19.txt
