# image-media-check-low-memory (disk_device_manager: don't unmount an image when its path can't be read)

Owner perf-scaling (4b00da). Draft PR #2351. Found 2026-12-27 in the low memory runs of block-cache-hash-no-wait (whose failed rounds were this bug).

## Bug
KFileDiskDevice::GetMediaStatus() takes every failed stat() of the image's path for "no media"; _CheckMediaStatus() then unmounts by force, once a second checked.

## Existing fixes (checked 2026-12-27)
RenkuOS PRs, issues and main: none (pr-watch searched too). Haiku: same code. air/OS: same function; 1d1d53625e and fa1c2985aa fix crashes nearby. R5OS #6180 is about
images made again with an old name and leaves the check as it is. #1916 (open) changes KDiskDeviceManager.cpp, not this file. The forks were checked after the first draft.

## Tests
- x86_64, VBox, 2026-12-27, one boot each (evidence/): see the PR table. The checks that failed for lack of memory: "General system error" (B_ERROR).
  In the test logs, "failed checks" per round also counts the renamed and deleted images, whose old path fails every second.
- To do: x86_gcc2h, real hardware, the four reviews, REVIEW.md, dupcheck.

## Reviews
- 2026-12-27, first version (6542be09c7), code reviewer: one blocker. A renamed image stayed usable, but devices were found by the old path: the renamed image could be mounted
  twice for writing, and a new image with the old name got the device of the renamed one. By reading, not reproduced. Also: a directory with the old name still unmounted it.
  Second version: devices are looked up by volume and node, and the check doesn't call stat() any more. Being tested, with these cases added; to be reviewed again.
  R5OS #6180 also looks devices up by node; this was written without its code.

## Second version, x86_gcc2h VM (2026-12-27, evidence/v2-x86_gcc2h-*), 215231864f with and without the fix
| Case | without | with |
|---|---|---|
| failed checks forced | unmounted | nothing to force, no stat() any more; stayed mounted |
| image renamed while mounted | unmounted by force | stays mounted |
| image deleted | unmounted | unmounted |
| new image with the name of a deleted one | does not mount | mounts |
| renamed image mounted a second time | mounted | refused, first one still mounted |
| registered image renamed, new image with the old name | does not mount, and the RENAMED IMAGE WAS CHANGED | right image mounted, renamed one unchanged |
| image replaced by another file at once | old one still mounted | unmounted |
| 14 rounds with almost no free memory | mounted in all | mounted in all |

- The low memory rounds did not hit the bug on 32-bit without the fix, so they only show that the fix does no harm there.
- Not tested with the fix: a directory with the old name. The run without the fix had left its files in the same folder. Test script corrected; the laptop run includes it.

## Review of the second version (77796335620d, code reviewer, 2026-12-27), all by reading
- Blocker: the path was looked up several times while a device was made. If it led to another file in between, or one lookup failed for lack of memory, an image could still get a second device.
  Third version (6c05387c6a): the device is only added if it opened the file that was looked up, checked again after the devfs has opened it.
- `diskimage unregister A` could unmount a renamed image when a new A exists. Third version: the old path isn't returned any more when it belongs to another file.
- The path is now looked up before the manager is locked, and the unregister call normalizes its path like the others.
- Left as on main: `diskimage unregister` with the new name of a renamed image doesn't find it (by ID it works).
- The third version is not tested yet. The x86_gcc2h results above are from the second one.

## Second version, x86_64 VM (2026-12-27, evidence/v2-x86_64-*), 215231864f with and without the fix
- 14 rounds with almost no free memory: unmounted by force in 2 without the fix, in none with it. With the fix, the old check would have failed 3 times for lack of memory.
- The other cases gave the same results as on x86_gcc2h, with one difference: without the fix, the registered image that was renamed was NOT changed here. On x86_gcc2h it was, once.
  So that damage on main was seen in 1 of 2 runs. The likely reason is timing (mkfs using the old device before the media checker removes it); not proven.
- The directory case is untested here too, for the same reason as on x86_gcc2h.

## Review of the third version (6c05387c6abf, code reviewer, 2026-12-27): no blockers, by reading
- Closed: the second device (a swap and swap back within the check remains, much narrower than on main) and the wrong image being unregistered.
- Fixed in a4eb23e992: the path is no longer looked up with the device locked when a program asks for it, the size is read from the open file, and a failed lookup returns its real error.
- Left: unregistering by path when the image's folder is gone too (by ID it works); `diskimage list` shows "???" for a renamed image whose old path belongs to another file.
- To do: tests of a4eb23e992 on both VMs and the laptop, /code-review, renkuos-pr-review.

## a4eb23e992 (current PR head) on both VMs (2026-12-27, evidence/v3-*), 215231864f with and without the fix
- x86_64 and x86_gcc2h: 0 failures with the fix. Without it, the same cases go wrong on both: a check made to fail, a rename, and a directory with the old name unmount the volume;
  a renamed image can be mounted a second time, and its first mount is then gone; a new image under a deleted or renamed name doesn't mount; an image replaced
  by another file stays mounted; unregistering a new image unmounts the renamed one.
- The directory case is now tested with the fix: stays mounted.
- 14 rounds with almost no free memory: no volume was unmounted in either build this time (earlier x86_64 runs without the fix: 3 of 14 and 2 of 14).
  On x86_64 without the fix, the image could be mounted a second time in 2 of these rounds; with the fix in none. 3 checks with the fix would have failed the old way.
- The renamed image was not damaged without the fix in either run, so that stays at 1 of 4 runs without the fix.
- The two x86_64 builds ran in separate sessions: the first attempt at the build without the fix stopped after an empty ssh answer.
- CI on a4eb23e992: x86_gcc2h failed because LICENCE.sof could not be downloaded, not because of the change; the rest passed. Needs a new run.
- To do: laptop run, /code-review, renkuos-pr-review, ponytail audit.

## Laptop run (2026-12-27), result in the PR
- XPS 15 9560, main 215231864f with #2249, #2271, #2272, #2273, #2287, #2351: all passed, no panics, `checkfs -c /boot` clean. No test-only change in the kernel and no run without the fixes,
  so it only shows no harm. Left: the last reviews.

## /code-review of a4eb23e992 (2026-12-27): five findings, all right, all by reading. New head 1e915f2dd6, being tested
- Unregistering a deleted image by name failed when its folder was gone too (worked on main): fixed, new test case GONE with a small program, as `diskimage` unregisters by ID.
- A failed delete could still unmount the image, as BFS marks the node first and takes it back: a deletion counts only when two checks in a row see it.
- The node of a deleted file could be reused for another image between the lookup and the manager's lock: the path is checked again when a device is found.
- Replacing an image unmounts its volume now: intended (the old file is deleted), said in the commit and the PR.
- btrfs never marks nodes as removed, NFS not when another machine deletes the image: such a volume stays mounted. Known limit, in the commit and the PR.

## Current version ea3046699b (2026-12-28 and 29, evidence/v4-*), 215231864f with and without the fix
- The tested code differs from ea3046699b only in one comment. Versions since 1e915f2dd6: dfc51ba566 (a deleted image can be unregistered by its name), 728456309c (only by a full path), ea3046699b (comment).
- The test script counts an error in the GONE case as a failure now, and has a new case REL (a relative name that only fits from the kernel's current directory). It fails on the older versions, on both
  architectures: 1e915f2dd6 fails GONE, dfc51ba566 fails REL (evidence/v4-older-version-*). ea3046699b passes both.
- x86_64, 14 rounds with almost no free memory: unmounted by force in 4 without the fix, in none with it. With the fix, the old check would have failed 2 times for lack of memory.
- x86_gcc2h: in none of the 14 rounds with either build, so there the low memory rounds only show that the fix does no harm.
- The first x86_64 low memory run with the fix ended in a kernel panic in the program loader. That is a separate bug (#2382, see kernel-elf-load-page-fault).
  The runs with the fix, and the x86_gcc2h run without it, had #2382 in them. The x86_64 run without the fix did not.
- Code review of the changes: no blockers.
- To do: the laptop with the current version.
- Without the fix, the renamed image was damaged in the x86_gcc2h run when a new image got its old name, and not in the x86_64 run.

## 2026-12-29: laptop run stopped, no result
The x86_64 laptop went down about 5 minutes into the ntfs low memory test, with one test kernel that contains #2272, #2383, #2249, #2382, #2351, #2287, and #1853. Cause not known yet. The PR stays a draft until it is (more in merged/bfs-put-vnode-journal-wait/STATUS.md).

## 2026-12-29: cause of the laptop crash found
An old ntfs bug (SMAP violation in ntfs_attr_pwrite() when memory is low), not this change. Reproduced on the unmodified nightly in a VM. Fix: branch ntfs-user-buffer-io, see IN-PROGRESS.md.

## 2026-12-29: laptop run passed, #2351 ready for review
XPS 15 9560, x86_64, ea3046699b: all cases passed, still mounted in six rounds with 2 to 4 MB free (evidence/v4-laptop-with-fix.txt). The approval was for 6c05387c6a; asked for a new look.
Build: fs-null-file-cache/evidence/laptop-2026-12-29-build.txt. Duplicate check clean, CI green, reviews done.
