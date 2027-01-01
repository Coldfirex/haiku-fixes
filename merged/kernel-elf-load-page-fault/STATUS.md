# kernel-elf-load-page-fault (kernel/elf: don't crash when a program can't be loaded)

**State: merged as RenkuOS PR #2382 (merge 17b7bfa1) on 2026-12-31 UTC.**

Owner perf-scaling (4b00da), branch elf-user-image-fault, draft PR #2382. Found 2026-12-28: a low memory run of image-media-check-low-memory (#2351) panicked here. That change isn't involved.

## Bug
elf_load_user_image() clears the bss of the mapped runtime_loader, reads its dynamic section and relocates it with plain memory accesses. A page that can't be loaded is
then an unhandled page fault in the kernel, and the kernel panics.

## Existing fixes (checked 2026-12-28)
RenkuOS main, PRs and issues: none. Haiku, R5OS and air/OS have the same code.

## Tests
- x86_64 VM, 2026-12-28 (evidence/): a program has 77 page faults from its start to its end; a test-only change makes one of them fail. Without the fix the kernel panics
  at the 2nd (clearing the bss). With the fix each of the 77 was made to fail, no panic, and 600 more failed starts used about 28 KB of memory.
- Speed, same boot, 12 blocks: median of the differences +19 us of about 2.2 ms per start (0.9 %), 4 of 12 blocks were faster with the fix. Both sides had user_memset(), so only the
  relocation part is compared.
- x86_gcc2h VM, 2026-12-29 (evidence/x86_gcc2h-*): 74 or 75 page faults. Without the fix the kernel panics at the 2nd (clearing the bss). With the fix each of the 74 was made to
  fail, no panic, no memory lost after 600 more failed starts. Speed: median of the differences +19 us of about 1.6 ms per start (1.2 %), 3 of 12 blocks were faster with the fix.
- To do: real hardware (x86_64 laptop).

## Limits
vm_soft_fault() itself can still panic when it can't reserve a mapping object. Not part of this change.

## Reviews
- Code reviewer (41552a9066): no blockers. /code-review high on the same commit: no important findings.

## 2026-12-29: laptop run stopped, no result
The x86_64 laptop went down about 5 minutes into the ntfs low memory test, with one test kernel that contains #2272, #2383, #2249, #2382, #2351, #2287, and #1853. Cause not known yet. The PR stays a draft until it is (more in merged/bfs-put-vnode-journal-wait/STATUS.md).

## 2026-12-29: cause of the laptop crash found
An old ntfs bug (SMAP violation in ntfs_attr_pwrite() when memory is low), not this change. Reproduced on the unmodified nightly in a VM. Fix: branch ntfs-user-buffer-io, see IN-PROGRESS.md.

## 2026-12-29: laptop run passed, #2382 ready for review
XPS 15 9560, x86_64: programs started in six rounds with 2 to 4 MB free, no panic. The page faults were not made to fail there, so it only shows no harm. Needs 2 approvals (kernel).
Build: fs-null-file-cache/evidence/laptop-2026-12-29-build.txt. Duplicate check clean, CI green, reviews done.
