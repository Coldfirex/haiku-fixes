# registrar: don't hang on shutdown after an app_server restart

**Depends on #1362.** This commit sits on top of #1362's commit and changes the same lines in `ShutdownProcess::Init()`, so please review and merge #1362 first; this PR then shows only its own commit.

If the app_server is restarted during a session (it crashed, or was killed; the launch_daemon starts a new one and the desktop keeps working), the next `shutdown -r` or power off never finishes. Tracker and Deskbar quit, no shutdown window appears, and the machine needs a hard reset. It only happens if a shutdown had already been started earlier in the same boot, even one the user cancelled.

The cause is in the registrar. It creates its GUI context the first time a shutdown is started and keeps it (`BServer::InitGUIContext()` connects once). The app_server makes each client the owner of the port it uses to talk to that client (`set_port_owner()` in `ServerApp.cpp`), so the registrar's port outlives the old app_server. The next shutdown builds its window on that dead connection: `BWindow::_InitData()` writes to the port, which works, and then waits forever for a reply. Thread stacks of the hung registrar:

```
thread "shutdown worker" waiting
  LinkReceiver::GetNextMessage <- ServerLink::FlushWithReply <- BWindow::_InitData
  <- BAlert::BAlert <- ShutdownProcess::_InitShutdownWindow <- _WorkerDoShutdown
```

The fix remembers which app_server team the GUI context was made for (the launch_daemon's data for the app_server job carries its team). When a later shutdown finds another team, it goes on without a GUI, the same path a boot without the app_server takes since #1362.

Without a GUI it also skips the check whether an app that does not quit is showing a modal window. That check asks the app_server over the same connection and hangs the same way. I found it while testing the first part: with an unsaved StyledEdit document the shutdown hung in `get_token_list()` <- `is_app_showing_modal_window()` <- `_QuitBlockingApp()` instead. Without a shutdown window there is also no "Kill" button to press, so such an app is now killed after the usual timeout.

What I am unsure about: whether reconnecting the registrar to the new app_server would be better than going on without a GUI. I did not try it: BApplication sets up more than the server link when it connects (fonts, screen data), and none of it is meant to be done twice.

## Found by / Standard / Other systems

- Found by: testing desktop shutdown paths for #1362 on the 32-bit VM (the hang is in stock RenkuOS too, not caused by #1362).
- Standard: none.
- Other systems: on Linux, a display server restart does not affect shutdown, which is done by the init system without a display connection.
- Haiku has the same code (`ShutdownProcess::Init()` and `_QuitBlockingApp()`).

## Revert plan

Revert this commit (one file, `src/servers/registrar/ShutdownProcess.cpp`). Nothing depends on it. A revert brings back the hang on a shutdown after an app_server restart; other shutdowns behave the same either way. No ABI or on-disk effect.

## How this was tested

Both Tier 1 targets, on Proxmox VMs from a snapshot (rolled back afterwards): RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, package revision 1), x86_64 and x86 gcc2 hybrid. On each, the registrar was built from the VM's tree plus #1362 and this commit (no warnings in the changed file) and installed in a repacked `haiku` package. Keys for the dialogs were sent with Proxmox `sendkey`; results were checked over ssh and with screenshots.

Reproduction, stock and with #1362 only: start `shutdown -a` and press Esc in the confirmation (cancelled), `kill -9` the app_server (the launch_daemon restarts it), then `shutdown -r`: hangs every time (x86_64: 2 of 2, stock; x86: 2 of 2, once stock and once with #1362). Without a shutdown earlier in the boot it did not hang (x86_64: 3 of 3).

Results with this commit:

| Case | x86_64 | x86 |
|---|---|---|
| Cancelled `shutdown -a`, app_server restart, `shutdown -r` | reboots | reboots |
| App_server restart with no shutdown before it, then `shutdown -a` | confirmation shown by the new app_server, Esc keeps the system up; `shutdown -r` reboots | same |
| Desktop, no restart: `shutdown -a` + Esc, then `shutdown -r` | system stays up, then reboots | same |
| Cancelled `shutdown -a`, app_server restart, StyledEdit with unsaved text, `shutdown -r` | reboots (StyledEdit is killed after the timeout) | reboots, 4 of 4 (the unsaved text is on a screenshot in 1 run; in the others the screenshot failed or was stale) |
| Desktop, no restart: StyledEdit with unsaved text, `shutdown` | its "Save changes" alert appears, Esc (Cancel) keeps StyledEdit and the system up | same |

The fourth case, with only the first part of the fix (no `fHasGUI` check before `is_app_showing_modal_window()`), hung on x86 (stuck in `get_token_list()` as described above).

## Known limits

- After an app_server restart, shutdowns run without the shutdown window until the next boot: there is no confirmation for `shutdown -a`, and an app that does not quit (for example one asking to save a document) is killed after the timeout instead of waiting for the user. Before this change, such a shutdown hung, and the hard reset lost the document as well.
- Desktop shutdown with no app_server restart is unchanged.

Assisted-by: Claude Opus 5.5
