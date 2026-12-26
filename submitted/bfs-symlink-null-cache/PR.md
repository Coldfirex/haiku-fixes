# bfs: don't panic when a long symlink gets no file cache

Creating a symlink with a target of 144 characters or more can panic the kernel when memory is low. This makes it fail with `B_NO_MEMORY` instead.

## What is wrong

A symlink whose target does not fit into the inode gets a file cache and a file map. `create_symlink()` does not check whether they could be created. Without a file cache, `WriteAt()` passes NULL to `file_cache_write()`, which accesses it:

```
PANIC: vm_page_fault: unhandled page fault in kernel space at 0x2c
file_cache_write + 0x00
bfs_create_symlink(fs_volume*, fs_vnode*, char const*, char const*, int) + 0x19f
common_create_symlink(int, char*, char const*, int, bool) + 0x71
```

## What changes

- `create_symlink()` returns `B_NO_MEMORY` when the file cache or the file map could not be created, as `Inode::Create()` does for files. The link is removed again when the transaction is aborted, as after a failed write.
- `bfs_read_link()` fails as well when a long symlink has no file cache. The new inode is published for a moment before it is removed, and a lookup that still has its ID from an old entry could get it then. This was found by reading the code; it was not reproduced.

Short symlinks are not affected. The change is +15 −3 lines in one file. Haiku has the same bug.

## Revert plan

Revert the commit. Nothing on disk changes, and nothing else depends on it.

## How this was tested

Change class: file system, write path (error handling). Tested in VMs only, on x86_64 and on 32-bit x86, on file system images; there was no run on real hardware. The new code only runs when an allocation fails, so the test kernel had an extra patch that makes `file_cache_create()` or `file_map_create()` fail for threads with a certain name. That patch is not part of this pull request. The checksums of the loaded kernel and add-on were compared with the build before each run.

| Test | `main` (c639abb951) | This change |
|---|---|---|
| Long symlink, no file cache | kernel panic on both architectures | "Out of memory", no link left behind |
| Long symlink, no file map | the link is created without a file map | "Out of memory", no link left behind |
| 400 more forced failures | not run | none succeeded, no link left behind |
| Targets of 100, 143, 144, and 1000 characters, no forced failure | created, and read back with the right length | the same, also after a remount |

After the forced failures, creating the same links without a failure worked, `checkfs` found nothing before and after a remount, and 50 files written after the failures were unchanged after the remount. `bfs_shell` still builds.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
