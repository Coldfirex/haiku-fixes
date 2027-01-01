**Please merge #2667 first.** This enables Revert after a time zone change. With the hardware clock set to local time, Revert then also needs the clock fix from #2667, or the clock is off by the zone offset. The two change different files.

## Summary

Fixes for the Time zone tab of the Time preferences.

- **Selecting a zone:**
  - **Cause:** with the hardware clock set to GMT, selecting a zone changes the preview text, which starts a new layout. `DoLayout()` selected the current zone again each time, so the new selection was lost, at once or when the displayed minute changed.
  - **Change:** the current zone is only selected in the first layout.
- **Current and preview time:**
  - **Cause:** `BView` counts `Hide()` and `Show()` calls, and they were also called without a change. The next change of "Hardware clock set to" then had no effect on them.
  - **Change:** they are only called on a change. The current time is also shown right at the start, and for a zone that is not in the list.
- **Revert:**
  - **Cause:** the button stayed disabled after setting a time zone, as the window wasn't told. Revert also worked through the selection in the list, so it couldn't restore a zone that isn't in the list, like GMT on a new installation, or one in a collapsed region.
  - **Change:** the window is told, and the current and old zones are kept apart from the list.
- **Set time zone:** the button is now disabled for regions and countries, where it did nothing.

## Revert plan

Revert the three commits, the last one first. Nothing else depends on them, and no settings are changed.

## How this was tested

Time built from `main` (a9d43d758f) without and with these changes, on hrev60072+4859 (built 2026-12-29) in QEMU, x86_64 and x86_gcc2h, with key and mouse messages sent to the application. The x86_gcc2h versions were compiled by hand with `g++-x86`, not with jam, and with empty ICU headers, as Time includes but doesn't use them. Except where noted, the results are the same on both architectures.

| | Before | With this change |
|---|---|---|
| GMT, zone selected | selection jumps back at once (x86_64) | selection kept |
| GMT, zone selected, minute changes | selection jumps back | selection kept |
| New installation (GMT), zone set | Revert disabled | Revert enabled |
| Then Revert | zone stays | GMT again |
| Zone set, regions collapsed, Revert | zone stays | old zone set and selected |
| Started with GMT, changed to local time | current and preview time stay visible | hidden |
| Started with local time, set again, changed to GMT | stay hidden | visible |
| Region selected | "Set time zone" enabled | disabled |

- **Also checked:** Revert from another tab restores the zone, and a current zone at the end of the list is scrolled into view at the start (both with this change).
- **With #2667:** the same results. With the hardware clock on local time, Barbados changed to Belize, then Revert: the clock is right. With only this change it is 2 hours behind.
- **Each commit** builds on its own (x86_64). After the tests only a pair of braces was removed; the x86_gcc2h object file is identical.

## Known limits

- Without #2667, the Revert button is still enabled after Revert, as on `main`.
- #1244 also changes `ZoneView.cpp`, so there may be a small conflict.
- Not tested: arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
