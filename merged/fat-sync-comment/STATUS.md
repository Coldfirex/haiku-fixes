# fat-sync-comment: STATUS

PR #1773 opened 2026-12-21: follow-up to #1615 (merged), comment in sync_all_files() naming the second cycle
(dosfs_unlink node lock vs vcache lock) that dcbeckman found in review.

Duplicate check: no other PR names sync_all_files besides #1615. Comment only: not built; lock claims checked
against main c95e0cc8e0 (dosfs_unlink WriteLocker then vcache_set_entry LOCK_CACHE_W; dosfs_io read lock).
REVIEW.md: 1 file, +4/-1, comment only, revert plan in PR.md; 32-bit/soak n/a (no code change).

## 2026-12-24: reviewer note taken in
dcbeckman (approval 12-23) and 12akakor both noted that dosfs_rename() (both vcache_set_entry() calls) and dosfs_rmdir()
also hold node locks at vcache_set_entry(). Checked in kernel_interface.cpp and taken in: amended to 7680969c43 (comment
only, names unlink, rename and rmdir; 80 cols), force-pushed with lease from aa182edf31. Both approvals now stale
(REVIEW_REQUIRED); asked both to re-approve (issuecomment-8037988681).

## MERGED 2026-12-24 as bac79fed (head 7680969c43, approved again by 12akakor, merged 18:18 UTC). 12akakor's non-blocking note: the commit message still names only dosfs_unlink().
