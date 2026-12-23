# Tracker: move desktop replicants back on screen after a mode change (RenkuOS/Source#1948)

When the screen resolution gets smaller, Tracker moves the desktop icons that end up off screen back on screen, but it leaves the replicants on the desktop where they were. A replicant near the right or bottom edge is then partly or fully off screen and out of reach of the mouse. For example, two Activity Monitor replicants stacked in the bottom right corner at 2560x1600: after a switch to 2560x1440 the lower one is cut off.

`BDeskWindow::ScreenChanged()` calls `CheckPoseVisibility()` for the icons, but nothing does the same for the desktop shelf. `BShelf` has no screen-change handling of its own, and its `AdjustReplicantBy()` only runs when a replicant is added. Haiku has the same code.

## The change

At the end of `ScreenChanged()`, when the screen frame changed, the new `_MoveReplicantsOnScreen()`:

- Moves the replicants that the new screen cuts off back inside it, by the smallest offset. When they are larger than the screen, their top left corner stays visible.
- Moves replicants that touch or nearly touch (within 8 pixels) together, by one offset, so that a stack of them keeps its layout instead of ending up on top of each other.
- Remembers where each replicant was before it was moved and puts it back there when the screen is large enough again, so a short switch to a smaller mode leaves the desktop as it was. A replicant the user drags elsewhere keeps its new place.

The view that is moved is the one on the desktop: the replicant itself, or the dragger that holds it. Replicants without a view (zombies) are skipped. The shelf file format does not change.

Known limits:

- The remembered places are kept in memory only. If Tracker quits while the screen is smaller, the shelf saves the moved positions, as it does for any replicant moved by hand.
- Replicants loaded at startup at a smaller mode than the one they were saved in are not moved until the next mode change; this is unchanged.
- A replicant whose dragger is a sibling (`BDragger::TARGET_IS_SIBLING`, the dragger a separate child of the desktop) is moved without its dragger. Most replicants, Activity Monitor's included, keep the dragger inside their view.

## Revert plan

One commit, two files (`src/kits/tracker/DeskWindow.cpp`, `DeskWindow.h`), additions only: `git revert` it. No file format or ABI change outside Tracker, and nothing depends on it.

## How this was tested

All runs compare the stock `libtracker.so` of main 2ee28948ca with this change. Each Tracker was started from its own folder with the library in `lib/`, and `listimage` confirmed which library was loaded.

- x86_64, VirtualBox (RenkuOS-64, build tree 76688df9fd), two stacked Activity Monitor replicants in the bottom right corner of 1024x768, switching 1024x768 -> 800x600 -> 640x480 -> 1024x768:
  - stock: both replicants stay off screen at 800x600 and 640x480 (only a sliver shows); positions never change;
  - this change: both are in the bottom right corner at 800x600 and at 640x480, still stacked and not overlapping; back at 1024x768 both are at their exact old positions (639,570 and 639,679).
- x86 (gcc2), Proxmox VM (hrev60072+3596) with standard VGA, the same two stacked replicants on a 1280x800 desktop, switching 1280x800 -> 800x600 -> 640x480 -> 1280x800: `libtracker.so` builds with gcc2 with no warnings in DeskWindow; stock leaves both replicants off screen at 640x480; this change shows both in the bottom right corner, still stacked; back at 1280x800 both are at their exact old positions.
- x86_64, real hardware (laptop, Intel graphics, intel_extreme), the reported case: two stacked Activity Monitor replicants in the bottom right corner of 2560x1600, switching 2560x1600 -> 2560x1440 -> 2560x1600:
  - stock: at 2560x1440 the lower (CPU) replicant is cut off at the bottom;
  - this change: both are moved up together and fully visible, still stacked; back at 2560x1600 both are at their exact old positions. The desktop icons are unchanged.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
