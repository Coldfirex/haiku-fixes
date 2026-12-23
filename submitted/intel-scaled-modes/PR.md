Title: intel_extreme: list the scaled high-DPI modes when the VBT panel size is a placeholder
Branch: intel-scaled-modes (c0cddb95e9 + 166ea20163 on main 32c6b96712)

POSTED 2026-12-23 as #1930; second commit pushed the same day before any review.

#703 added intermediate modes for high-DPI laptop panels (2560x1600, 2560x1440, 2304x1296, 2048x1152), scaled by the panel fitter. Before it merged, a check was added so that external monitors never get these modes: they are only listed when the VBT's panel timing is at least 3000 pixels wide and matches the EDID's native timing. Some VBTs carry a placeholder there. The Dell XPS 15 9560 that #703 was tested on has a 3840x2160 panel, but its VBT LFP entry says 1366x768, so since #703 merged the modes have never been listed on it. A mode saved by the earlier test build still worked, because the panel fitter scales it, but Screen preferences could not choose it again.

This change decides by the port the EDID was read from, with the same `IsInternalPanel()` that the port's `SetDisplayMode()` already uses to decide whether to scale, and takes the native width from the EDID. Only when there is no port (the EDID the VESA BIOS gave at boot) does it compare with the VBT size, as before. External monitors still get no intermediate modes: on DisplayPort and DDI ports, `IsInternalPanel()` is only true for port A, and on Gen9+ with VBT child devices only when the VBT marks port A as eDP.

The second commit closes a gap #703 already had: `intel_set_display_mode()` gives every connected port the same mode, so with a monitor connected next to the panel, an intermediate mode would reach the monitor with nominal timings and no panel fitter. The modes are now only offered when the panel's port is the only one in `gInfo->ports` (the ports the mode set drives). Where the driver adds a port on hot-plug (Valleyview HDMI), it rebuilds the mode list, so this is checked again. Thanks to alan-6b for pointing this out.

One file, `src/add-ons/accelerants/intel_extreme/mode.cpp`, two commits, +46/-13. No ABI change.

What I am unsure about: I tested one laptop. A laptop whose internal panel is on port A but whose VBT has no child devices and that is not flagged mobile would still not get the modes; that is the same rule the mode set uses to scale, so the list and the mode set agree.

Near #1453 (ltouati, hot-plug): both change `create_mode_list()` around the EDID loop, in different lines. Not a duplicate, but whichever merges second may need a small rebase.

## Revert plan

Revert the one commit. Nothing depends on it; the mode list goes back to the #703 behaviour (no intermediate modes when the VBT panel size is a placeholder).

## How this was tested

Hardware: Dell XPS 15 9560, Intel HD Graphics 630 (PCI 8086:591b, Kaby Lake), eDP panel 3840x2160 (EDID SHP1476) on DDI A; the NVIDIA GTX 1050 Mobile is not used by RenkuOS. Base: nightly hrev60072+3596 (main 4e920a21cf, built 2026-12-22). The accelerant was built from this branch's accelerant sources (same as main for the accelerant) and loaded from `~/config/non-packaged/add-ons/accelerants`; `listimage` of app_server showed the test accelerant loaded in each run.

- Control, same sources without this change: `screenmode -l` lists 76 modes; of the four intermediate modes only 2048x1152 and 2560x1440 appear (from the standard list, at 84 Hz and 55 Hz); 2560x1600 and 2304x1296 are missing.
- With this change: 82 modes; 2048x1152, 2304x1296, 2560x1440 and 2560x1600 are listed at 60 Hz.
- With this change, `screenmode` set 2560x1600, 2304x1296, 2048x1152 and 3840x2160 in turn; `screenmode` reported each at the requested size at 60 Hz. DPMS off and back on worked.
- Second commit, same laptop (panel only): still 82 modes with all four intermediate modes listed, and 2560x1600 sets.
- Then back to the stock accelerant; the mode list and the saved mode were as before.
- Builds: x86_64 (VirtualBox build machine) and x86_gcc2 (VM), no warnings in the accelerant.
- Not tested: an external monitor on this laptop (no monitor attached). By the code, a second connected port keeps the intermediate modes out of the list, and an external port is never internal (see above).

🤖 Generated with [Claude Code](https://claude.com/claude-code)
