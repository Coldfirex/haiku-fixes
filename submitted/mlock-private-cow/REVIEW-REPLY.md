Howdy! You're right: once the lock is dropped, the area at `areaStart` can be split, shrunk or replaced, and the second block then skipped `[end, areaEnd)`.

Fixed in fc7c4b666e, a separate commit so it's easy to review (I can squash it if you prefer). The second block now loops over every area in `[areaStart, areaEnd)` under one lock: it looks the area up at `position`, returns `B_BAD_ADDRESS` on a gap and `EINVAL` on a non-anonymous area, marks that area's part, and moves to its clamped end. Each pass makes progress, because the area found contains `position`. The same loop covers `munlock()`, so I didn't add a separate lock-held-through path for it.

Tested on an x86_64 VM (the same kernel set as before, plus this commit):

- New test, `mlock_split_race`: one thread runs `mlock()`/`munlock()` on 64 anonymous pages while another keeps replacing 8 pages in the middle with a gap, then a shared file mapping, then anonymous memory again. 3 runs of 120 s, about 34 M calls each, returned only 0, `ENOMEM`/`EFAULT` and `EINVAL`. There were no panics, and a final `mlock()`/`munlock()` of the restored range worked. Which result a call gets depends on timing, so the test can't show the skipped range itself; it checks that the second pass handles every shape safely.
- The earlier tests are unchanged and pass: the behaviour check, the private-mapping truncate race (3 × 120 s, about 1.4 M `mlock()` calls and 2.8 M truncates each) and the shared race (2 × 60 s).
- x86_gcc2: `kernel_x86` builds with no warnings in `vm.cpp`.

Agreed on the order: this should merge after #1088.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
