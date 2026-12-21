# fat-sync-comment: STATUS

PR #1773 opened 2026-12-21: follow-up to #1615 (merged), comment in sync_all_files() naming the second cycle
(dosfs_unlink node lock vs vcache lock) that dcbeckman found in review.

Duplicate check: no other PR names sync_all_files besides #1615. Comment only: not built; lock claims checked
against main c95e0cc8e0 (dosfs_unlink WriteLocker then vcache_set_entry LOCK_CACHE_W; dosfs_io read lock).
REVIEW.md: 1 file, +4/-1, comment only, revert plan in PR.md; 32-bit/soak n/a (no code change).
