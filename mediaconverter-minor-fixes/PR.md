# Pull request description

Title: MediaConverter: small fixes (leaked messages, blocking alerts, file info)

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaconverter-minor-fixes` (not pushed yet). Four independent commits, each of which can be reverted on its own.

1. **Don't leak forwarded messages.** The window detached the `B_REFS_RECEIVED` message from the open panel, and the application detached `CONVERSION_DONE_MESSAGE`, before forwarding them with `BMessenger::SendMessage()`. That sends a copy, so the detached messages were never deleted. They are now forwarded without detaching.
2. **Don't wait for alerts in the converter thread.** "Multi-track file detected" (a file with more than one audio or video track) and "Selected directory not found" (the output folder went away) were shown with a synchronous `Go()` in the converter thread. The conversion stopped until someone clicked the button: an unattended batch stopped at the first such file, and Cancel did nothing in the meantime. Both alerts are now shown without waiting, and the conversion continues as it did after the click.
3. **Fix the audio sample size and frame rate in the file info.** The plural-aware "# bit(s)" text was overwritten by an older string right after it was made. The frame rate was `field_rate / interlace`, which shows "inf fps" when a decoder leaves `interlace` at 0.
4. **No alert for each file added from a read-only folder.** Until an output folder is chosen, adding a file makes its folder the output folder. For a folder that can't be written to, this showed an alert and fell back to /boot/home, once for every file added, while holding the window's lock. Now the source folder is used only when it can be written to; otherwise the current output folder stays, and the window shows it.

## Revert plan

Revert any of the four commits on its own (5f6d089, 0122bb0, e4bce3e, 8e5a45a). None depends on another, and nothing else depends on them.

## How this was tested

MediaConverter was driven through scripting (`hey`) on RenkuOS x86_64.

- Multi-track alert: converting a file with two video streams. On main, the conversion waited for the alert; the test script had to close it before the status said "Conversion completed". With this PR, the conversion finished in 1 s; the alert was still on screen afterwards, so it is shown, just not waited for.
- Output folder removed before converting: on main, the conversion waited for "Selected directory not found" until the script closed it. With this PR, the file was written to /boot/home at once, and the alert was still on screen.
- Read-only folder: three sounds from /boot/system/data/sounds were added at once. On main, MediaConverter stopped answering scripting while the per-file alerts were open, because the application thread was inside the alert's `Go()`. With this PR, there was no alert, the 3 files were in the list, and the output folder showed /boot/home.
- File info: by review. The bit-size string is now the translated plural form. The frame-rate change only affects `interlace == 0`, and none of the test files have that.
- Leaks: by review. The forwarded messages still arrive. `B_REFS_RECEIVED` sent to the main window, the way the open panel sends it, added both files on main and with this PR. The end-of-conversion status appeared in every case of the test run.

The rest of the test run (quality, trim, cancel, a failing audio encoder, defaults) behaved the same as on main.

On a 32-bit Proxmox VM, MediaConverter built for x86_gcc2 (no warnings) gave the same results for the multi-track file, the removed output folder and the read-only folder.

Assisted-by: Claude Opus 5.5
