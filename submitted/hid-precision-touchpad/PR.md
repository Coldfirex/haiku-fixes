**Depends on #1010** ("i2c_hid: use a plain interrupt as input-ready line"). This branch is on top of it, so the first commit here is #1010's. Only the second commit, "hid_shared: add a protocol handler for Precision Touchpads", is new. I'll rebase once #1010 is merged.

A Windows Precision Touchpad (a digitizer Touch Pad collection with per-contact reports) was only published as a mouse and a tablet. i2c_hid put it in mouse mode, so input_server's touchpad support (two-finger scrolling, tapping, the touchpad preferences) never saw it.

### What this does
- Adds `TouchpadProtocolHandler` to hid_shared. It takes a Touch Pad collection, sets Device Mode to touchpad (3) and publishes the device in `input/touchpad/`. It serves `MS_IS_TOUCHPAD` / `MS_READ_TOUCHPAD` like the PS/2, SMBus and Elan I2C touchpad drivers. If the mode can't be set, the device is left to the existing handlers as before.
- Reads contacts in parallel and hybrid mode and drops contacts without confidence (palms). Each contact keeps its slot while it's on the pad.
- Like i2c_elan:
  - reports one position that follows the moving finger;
  - on a clickpad, a click with two fingers or in the bottom-right corner is a right click, and a three-finger click is a middle click;
  - two- and three-finger taps are right and middle clicks.
- Dragging while the thumb holds the pad down follows the moving finger, so the drag no longer stops early at the pad edge. When the followed finger changes, one frame reports the pad untouched with the button still held, so movement_maker restarts the movement without a jump.
- Contacts are released after 100 ms without a report, as Linux does for these devices, because i2c_hid's input thread drops reports that arrive while no one is waiting. Unchanged frames aren't passed on, since they make movement_maker drop the movement it has gathered so far.
- `HIDReportItem` gets a `Maximum()` accessor. Only i2c_hid builds the handler (`HID_TOUCHPAD_PROTOCOL_HANDLER`): usb_hid sends every report as an output report, so the Device Mode feature report would go out with the wrong type, and no USB Precision Touchpad has been tested; bluetooth_hid and hyperv_hid cannot send reports. If the mode cannot be set, or no handler can be added after it was, the device stays a mouse as before.

## Revert plan

Revert 869c70abf. Nothing else depends on it. Precision Touchpads on I2C HID are then again published only as a mouse and a tablet, without input_server's touchpad features.

### Testing
- Dell XPS 15 9560 (Synaptics I2C HID touchpad 06cb:7a13, 5 contacts, clickpad), with #1010:
  - the device is published as a touchpad;
  - two-finger scrolling (WebPositive and others), pointing, tapping, clicking (including two-finger and corner clicks) and thumb-held dragging work in all directions.
- usb_hid, bluetooth_hid and hyperv_hid build without the handler (x86_64 and x86_gcc2).
- 2026-12-10, after review: rebuilt on main 0979bbbbbc with the i2c_hid-only handler, the mouse-mode fallback and SPDX lines; retested on the same laptop (touchpad published, pointing, scrolling, taps, clicks and thumb drags work); x86_64 and x86_gcc2 builds of all four drivers clean.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


