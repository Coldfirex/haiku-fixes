Follow-up to #1615, as promised there. `sync_all_files()` notes the nodes under the vcache lock and syncs them after dropping it. Its comment gave only one reason: the removed node that `put_vnode()` frees.

@dcbeckman found a second one in review: syncing a file takes its node lock in `dosfs_io()`, while `dosfs_unlink()` holds that node lock and waits for the vcache lock in `vcache_set_entry()`. This adds it to the comment, so that nobody takes the lock around the loop again.

Comment only, no code change.

## Revert plan
Revert the single commit; it changes only a comment.

## How this was tested
Not built or run: it changes only a comment. I checked the claims against the code on main: `dosfs_unlink()` takes the node's `WriteLocker` before it calls `vcache_set_entry()`, which takes `LOCK_CACHE_W`; `dosfs_io()` takes the node lock with `rw_lock_read_lock()`.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
