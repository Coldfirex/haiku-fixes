# fat-null-file-cache

Panic when a file's cache can't be created. Branch fat-null-file-cache (local), on main c639abb951:
c912b1908f fat: fail when a file cache can't be created
e546550653 fat: report why an existing file can't be opened

## Seen
VM 108, 2026-12-26, vm 85% + revio/hdd/dentry on FAT: ASSERT FAILED support.cpp:1374 (v_type == VDIR), low resource manager,
free_vnode() -> _dosfs_fsync() -> sync_clusters().

## Forced failure test (x86_64, VBox, test-only patch: file_cache_create()/file_map_create() fail by thread name)
300 creates per function, long names, then 200 opens each after a new mount.
| | c912b1908f | main |
|---|---|---|
| create | 600 of 600 fail with ENOMEM, no entry left, same name can be created after | "works", then no cache |
| unmount | ok | General system error |
| open after a new mount | no panic, contents right, but the error was ENOENT -> second commit | PANIC, page fault at 0x0 |
| fsck.fat -n of the volume | clean | not checked |

## Open
- done 2026-12-26 02:26: rerun with both commits (fnc-vbox2.sh): 600 of 600 creates and 400 of 400 opens fail with ENOMEM, everything works
  after, contents right, unmount ok, fsck.fat -n clean
- 32-bit (VM 109, fnc-109.sh, queued): low memory soak on FAT + forced failures, fix and base
- reviews running (code-reviewer agent, /code-review); then low memory soak on x86_64, dupcheck, PR.md with revert plan
- siblings, read 2026-12-26, own small changes after this one (from reading only, not reproduced):
  iso9660 (get_vnode hook stores the result unchecked, read hook passes it to file_cache_read() -> panic on NULL), exfat (both
  Inode constructors, ReadAt() the same), nfs4 (Inode::CreateInode()), btrfs (constructors). bfs_create_symlink is bfs-reset's.
