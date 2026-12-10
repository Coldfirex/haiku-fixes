# CodyCam: fit the video settings window to the controls

CodyCam's "Video settings" window is too small for the camera's controls. The user has to scroll far to the right to see them all, and making the window bigger doesn't help.

**Cause:** the window has no layout, and it takes the size of the controls view. The media theme makes that view 600 × 400 pixels for windows without a layout. Anything wider than that can only be scrolled to. Enlarging the window doesn't change the view's size.

**Fix:**
- The window gets a layout.
- It opens at the size the controls need, up to 90% of the screen, and is moved fully onto the screen.
- It can be resized, and the controls follow.
- This follows how the Media preferences show the same views: in a layout, given a size hint.

**Also fixed, in the same handler:** when the camera's parameter web changes and the new one can't be had, `fView` was left pointing at the deleted view. The next change would remove and delete it again. It is now cleared.

## Revert plan

Revert this commit. Nothing depends on it. The window goes back to 600 × 400 with scrolling.

## How this was tested

- **With a camera (XPS laptop):** the settings window opens showing all of the camera's controls. Before, the user had to scroll far to the right.
- **Without a camera (x86_64 VM):** a test program shows the audio mixer's controls in a window built the old way and the new way (`ctlwin.cpp`). The mixer is much wider than any camera.

  | Window | Opens at | Visible strip | Left to scroll | After resizing to 1152×720 |
  |---|---|---|---|---|
  | Old | 601×401 | 595 px | 5263 px | unchanged: 595 px visible, 5263 px to scroll |
  | New | 1152×387 (90% of the screen width) | 1146 px | 4712 px | the controls resize with the window |

- **Builds:** built with g++ on x86_64, and `CodyCam.cpp` compiles with gcc 2.95 (x86_gcc2).

Assisted-by: Claude Opus 5.5
