**Rebased on 2026-12-28** onto main at 115aa032d6, after #1453 (Haswell HDMI hot-plug) changed the same code. #1930, which this branch was stacked on, merged on 2026-12-23. The four commits are this change (the fourth answers the first review).

## Summary

On a laptop whose internal panel scales lower modes, the refresh rates shown for those modes were not real. The panel always runs at its own timing, but the mode list and the current mode carried the requested one. On a Dell XPS 15 9560 (3840x2160 panel), Screen showed 2560x1600 at 75 Hz, while the driver log said `Hardware mode will actually be 3840x2160 at 59Hz`. Choosing "75 Hz" changed nothing but the label.

The driver now reports the refresh rate the panel really runs each mode at, both in the mode list and for the mode it sets. app_server keeps the mode the driver set; a small app_server change stops it from setting that mode again on every workspace switch.

## What changed

1. **intel_extreme: let the ports tell which timing they send.** The LVDS, DisplayPort and DDI ports each decided inside `SetDisplayMode()` whether an internal panel gets the requested timing or its own (with the panel fitter scaling). That decision moves, unchanged, into a new `Port::ScaledTiming()`, so the mode code can ask for it without setting a mode. Ports without a panel return the requested timing. No change in behaviour; most of this PR's line count is this move.
2. **intel_extreme: report the refresh rate a scaling panel runs at.** When an internal panel is the only display, every listed mode gets the refresh rate of the timing the port really sends (only the pixel clock changes, so width, height and totals stay as listed), and modes that become identical are listed once. After a mode set, the panel's refresh rate is written back to the caller's mode and to the driver's current mode. With another display connected, nothing changes. Nothing changes either on machines with a port that #1453 made hot-pluggable (Haswell HDMI): the mode list and the current mode stay when a monitor is plugged in, and the monitor would then be sent the panel's refresh rate.
3. **app_server: no new mode set when the driver already set the request.** A saved mode (such as the 75 Hz one above) now differs from the mode the driver set for it, so `Screen::SetMode()` saw a change on every workspace switch and reprogrammed the display each time. `Screen` now remembers the last mode asked for and the mode the driver set for it, and treats asking for it again as no change. Any other change of the current mode still leads to a mode set. Setting the current mode again after a resume (#1746) keeps the remembered request, so the next workspace switch does not reprogram the display either.
4. **intel_extreme: no trace for every listed mode, return the whole timing.** From the first review: `ScaledTiming()` runs for every listed mode, so its traces now stay quiet there and print only during a mode set; and the whole corrected timing always goes back to the caller, not only the pixel clock and not only when the clock changed, since `intel_propose_display_mode()` may have changed the totals.

This PR changes about 435 lines. It is over 400 because of the move in the first commit, which has no logic change; the second and third commits are about 130 lines together. The app_server commit belongs with the driver one: without it, the driver change makes every workspace switch with a saved non-list mode set the mode again.

Other systems: upstream Haiku keeps the requested mode as the current mode, as RenkuOS did. Haiku's a40b01c172 (2026-12-19) changes `Screen::SetMode()` to ignore `B_PARALLEL_ACCESS` when comparing modes, a different cause; it still compares the timing exactly, so it would not cover a driver that sets another timing than the one asked for. R5OS and air/OS have the plain `memcmp()` comparison and no refresh write-back.

## Revert plan

Revert the four commits (or the app_server one alone). Saved settings stay valid: a saved mode is set as before, and the stock driver reports it as before.

## How this was tested

**Rebased head (e3740199f1):** built locally at 320b825ffd, before the last small change in `intel_set_display_mode()` (the timing now always goes back to the caller); CI builds the new head. x86_64: `app_server` and `intel_extreme.accelerant` build and link. x86_gcc2: `Ports.o`, `mode.o` and app_server's `Screen.o` compile with gcc 2.95. No warnings in the changed files on either. This head has not been run yet; a run on the XPS 15, with suspend and resume, will follow. The tests below ran on the heads before the rebase. The Haswell exception and the resume case are checked by reading the code only.

**Before the rebase:** Dell XPS 15 9560, HD Graphics 630 (PCI 8086:591b), internal 3840x2160 eDP panel only, build hrev60072+3596 (built 2026-12-22), with #1930 and this branch built at 3596 for x86_64. The test accelerant was installed in non-packaged and the test app_server through a user launch override; `listimage` showed both loaded, and their md5s matched the builds.

- Mode list with the fixed driver: 82 modes, all at 60 Hz (rounded; the panel runs at 59.x Hz), including 2560x1600, 2304x1296, 2048x1152 and 3840x2160. The saved "2560x1600 75 Hz" mode now reports 60 Hz after boot.
- Workspace switches between two workspaces that store the same 75 Hz mode (1 → 2 → 1), counting the driver's mode sets in the syslog: stock app_server 2, this app_server 0.
- Stress, with this driver and app_server: 200 switches across the four workspaces (250 ms apart) with a mode change every tenth (2560x1600, 2048x1152, 3840x2160, 1920x1080), 257 s. app_server stayed the same process, the syslog has no crash, debug_server or "Unable to set" lines, and the screen ended in a valid mode.
- After the tests the stock driver and app_server were restored, and the saved mode and workspaces file came back unchanged.
- After the review fix (c47ba0e402), rebuilt and rerun on the same laptop: 82 modes, all 60 Hz; the "Using EDID detailed timing" trace appears 5 times in the test boot, once per mode set, the same as the stock boot before it; workspace switch 1 → 2 → 1 still 0 mode sets; a 2048x1152 set goes through the normal path (`screenmode` asks to confirm and reverts after 10 s without an answer, on stock too). Stock restored after.
- x86_gcc2: `Ports.o`, `mode.o` and `Screen.o` compile with gcc 2.95 (jam exit 0, no warnings in these files). Repeated for c47ba0e402: clean.

Not tested: an LVDS or a pre-Gen9 DisplayPort panel (their code path moved unchanged), and an external monitor (none attached; with one, the new code does nothing).

🤖 Generated with [Claude Code](https://claude.com/claude-code)


