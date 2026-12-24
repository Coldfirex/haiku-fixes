# Tracker: desktop replicants stay off screen after a resolution change

Owner: perf-scaling (4b00da). Branch replicant-screen-change, commit 3188b03a71 on main 2ee28948ca.
Files: src/kits/tracker/DeskWindow.cpp, DeskWindow.h (+117 lines, no lines removed).

## The bug

User report 2026-12-23: after a test switched the laptop from 2560x1600 to 2560x1440, the lower of two
Activity Monitor replicants in the bottom right corner was cut off at the bottom.

BDeskWindow::ScreenChanged() calls PoseView()->CheckPoseVisibility() to move desktop icons back on screen,
but nothing moves the replicants on the desktop shelf. BShelf has no screen-change handling of its own, and
its AdjustReplicantBy() only runs when a replicant is added. Haiku has the same code.

## The fix

At the end of ScreenChanged(), when the frame changed, _MoveReplicantsOnScreen():
- finds the view on the desktop for each replicant: the replicant, or the dragger that holds it
  (TARGET_IS_CHILD); zombies (no view) are skipped;
- groups replicants whose places touch or are within 8 px, so a stack moves as one;
- moves each group by the smallest offset that puts it inside the screen; if the group is larger than the
  screen, its top left corner stays visible;
- remembers each replicant's place ("home") and where it was put, in memory. When the screen grows again,
  the replicants go back home. A replicant that is no longer where it was put was dragged by the user, and
  its current position becomes its new home.

v1 (each replicant moved on its own, no memory) was dropped after the VBox test: it put the two stacked
replicants on top of each other, and they stayed moved after switching back.

## Known limits (stated in the PR)

- The home positions live in memory only. If Tracker quits while the screen is smaller, the shelf saves the
  moved positions.
- The startup case is not handled: replicants saved at a larger mode and loaded at a smaller one stay where
  they are until the next mode change. Same as before the change.
- With TARGET_IS_SIBLING the dragger is a separate child of the desktop and is not moved with its replicant.
  Most replicants, Activity Monitor's included, use TARGET_IS_PARENT (the view holds its dragger).
- Groups are moved independently; two separate groups can still end up overlapping on a much smaller screen.

## Tests

- VBox x86_64, A/B, 1024x768 -> 800x600 -> 640x480 -> 1024x768, two stacked ActivityView replicants
  (639,570 378x107 and 639,679 378x87). Each Tracker started from its own folder, library checked with
  listimage. Stock: both stay off screen (only a sliver shows at 800x600), positions never change. Fix: both
  in the bottom right corner at 800x600 and 640x480, still stacked, not overlapping; back at 1024x768 both are
  at their exact old positions. evidence/vbox-x86_64-ab-2026-12-23.txt, screenshots in evidence/.
- VM 109 x86_gcc2 (hrev60072+3596): gcc2 build of libtracker.so, base and fix, jam 0, 0 warnings in
  DeskWindow. The virtio GPU did not switch modes, so no screen test there.
  evidence/vm109-x86_gcc2-build-2026-12-23.txt.
- Laptop (real hardware, Intel graphics, hrev60072+3596), the reported case 2560x1600 75 Hz -> 2560x1440 -> back,
  with the user's shelf: stock cuts off the lower (CPU) replicant at 2560x1440; fix shows both, moved up
  together and still stacked; back at 2560x1600 both are at their exact old positions. Icons unchanged.
  evidence/laptop-x86_64-ab-2026-12-23.txt, screenshots in evidence/.
- VM 109 x86_gcc2 screen test (16:42, own snapshot, vga std for the run, rolled back after): same shelf on 1280x800,
  1280x800 -> 800x600 -> 640x480 -> back. Stock: replicants off screen at 640x480. Fix: both in the corner, stacked;
  back at 1280x800 both at the exact old positions. evidence/vm109-x86_gcc2-ab-vga-std-2026-12-23.txt, screenshots.

## Pre-PR checks

- Duplicate check 2026-12-23: no RenkuOS PR (open or merged) touches desktop replicant placement; the HiDPI
  tray work (#1235, #1241, #1242) is unrelated. Haiku master: Shelf.cpp and DeskWindow.cpp history unrelated.
  air/OS (airos-works/haiku) and R5OS (r5-operating-system/r5os): nothing.
- Completeness review (2026-12-23):
  - Locking: ScreenChanged() runs in the desk window's thread with the window locked; every view moved is a
    child of that window's PoseView. No other thread touches fReplicantPlaces.
  - Lifetime: map keys are only compared, never dereferenced. The map is rebuilt on each call from the views
    that exist now, so entries for removed replicants are dropped; a new view at a reused address is treated
    as moved by the user (its current position becomes its home).
  - Siblings: icons are handled by CheckPoseVisibility(); the shelf's own AdjustReplicantBy() is unchanged.
  - 32/64-bit: only float/BPoint/BRect arithmetic and size_t indexes; gcc2 and gcc 13 build clean.
  - Style: tabs, 80 columns, comments describe what the code does.
- REVIEW.md pass (2026-12-23):
  - §1: Signed-off-by and Assisted-by present; summary written by me; no code from another project.
  - §2: 117 lines, under the 400-line cap.
  - §3: userland (Tracker): 1 area reviewer, smoke pass. Both Tier 1 targets build (x86_64, x86_gcc2).
  - §4: not a high-risk path.
  - §7: revert plan in PR.md.
  - §9: behaviour change only on a screen frame change; no file format change; the shelf file keeps its
    format.

## SUBMITTED 2026-12-23 as RenkuOS/Source#1948 (Coldfirex:replicant-screen-change, 3188b03a71 on main 2ee28948ca; main had no DeskWindow/Shelf change since). Needs 1 area reviewer (§3 userland).

## MERGED 2026-12-23 as f3caf70166 (12akakor approved 3188b03a71, merged 23:32 UTC).
