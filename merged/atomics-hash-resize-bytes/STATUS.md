# AtomicsHashTable: resize to slots, not bytes (branch atomics-hash-resize-bytes, #2273, MERGED 2026-12-27 as 8edd2787)

- Fixes issue #2225 (ilfelice, 2026-12-26 12:59Z, same cause and same change suggested, before this branch). I had missed it: dupcheck looks at PRs, not issues.
- Bug: ResizeNeeded() returns bytes, _Resize() wants slots. Since #1534 new names in the entry cache can each rebuild the table.
- Tested on x86_64 (VBox) and x86_gcc2h (VM 109), base and fix on main 215231864f, 2026-12-26: tables in the PR, output in evidence/. Tested commit 5c0e9fea83; the
  PR head has the same code, only the commit text changed.
- Open question: four threads in one x86_64 round were about 12% faster without the fix (102,777 against about 92,000 rounds). One boot each, cause unknown.
- Reviews: code reviewer: no blockers, wording corrected; /code-review: no findings. Ponytail audit: Bugs none; Risk low; Scale: cost per new name no longer grows with
  the cache; Slow: chains slightly longer, not visible in cached stat(); Lean: one line.
- Dupcheck: only #2232 (own) shares a function name, merges cleanly. CI: all 7 pass.
- Self-review against REVIEW.md 276548e0d9 (2026-12-26): no blockers. Trailers, size (3 lines), revert plan, CI, merge with main fc1869d04a are fine. The only user is
  the kernel VFS, so the high-risk row applies: 2 approvals, real hardware, stress run (four threads, done in the VMs).
- Still to do: real hardware (laptop, FIRST in its queue, needs a test kernel, waits for the user). The user decided on 2026-12-26 to ask for review before this run; add the result to the PR.
- Follow-ups, by reading only: resize outside the lock; generation rollover removes up to 8192 entries under the lock; every hit writes to the entry; slots of
  removed entries are not reused; Add() copies the name before looking for it.

## 2026-12-27: tested on real hardware by ilfelice (reporter of #2225)
- https://github.com/RenkuOS/Source/pull/2273#issuecomment-8122910908: i9-12900H, BFS on NVMe, +4281 kernel with only this line changed (not a build of the branch).
  First mail sync after a reboot 76 s without, 7 s with, one reboot each. No stress run, no 32-bit, no longer use. Added to the PR description.
- Still to do: our own run on the laptop, as the stress run on real hardware.

## 2026-12-27: MERGED (8edd2787e3), and our laptop run
- Dell XPS 15 9560 (8 CPUs, 32 GB, NVMe), main 215231864f with and without this change, evidence/x86_64-laptop.txt, posted on the PR after the merge.
  Create a file 8.3 to 15.9 ms without, 0.08 to 0.10 ms with; worst new name 15.7 ms / 0.0019 ms; no errors, no panics.
- The four threads were not slower with the change here (about 214,000 rounds in both, and 22,482 in the first round without it), so the 12% from the VM was not seen again.
- Benchmarks: a base from 2026-12-23 up to this merge (4281 included) that opens or creates many files is affected by the bug.
- The follow-ups above are still open.
