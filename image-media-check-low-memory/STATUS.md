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
