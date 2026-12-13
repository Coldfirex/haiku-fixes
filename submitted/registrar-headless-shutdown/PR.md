# registrar: don't deadlock on shutdown without app_server

When RenkuOS boots without the app_server (a headless boot with the app_server service disabled through a launch_daemon settings override), `shutdown -r` never returns and the machine never reboots (power off goes through the same code). From then on, every roster request (for example `roster`) blocks too.

The cause is a self-deadlock in the registrar. `ShutdownProcess::Init()` runs in the registrar's main thread and calls `InitGUIContext()` to find out whether it can show the shutdown window. That looks up the app_server with `BMessenger`. When the launch_daemon has no app_server job, `BMessenger` falls back to asking the roster for the app_server's port. That is a synchronous request to the registrar itself, so the main thread waits for a reply that only it could send.

The fix initializes the GUI context only when the launch_daemon knows the app_server (`BLaunchRoster().GetData()`, the same lookup `BMessenger` already tries first). Without an app_server, the shutdown runs without a window, a path the code already supports (`fHasGUI` false). On a normal desktop the lookup succeeds and nothing changes.

What I am unsure about: nothing specific. If the app_server job exists but the server is not running (crashed, or still starting), the lookup succeeds and the behaviour is the same as before this change.

## Found by / Standard / Other systems

- Found by: testing whether RenkuOS can boot to a command line only (launch_daemon override disabling app_server, Tracker, Deskbar and `x-vnd.Be-POST`, with `consoled` on the text console). Everything else worked; shutdown hung every time.
- Standard: none.
- Other systems: Linux and the BSDs shut down the same way with or without a display server; the init system does not depend on it.

## Revert plan

Revert 8eb5a19156 (one file, `src/servers/registrar/ShutdownProcess.cpp`). Nothing depends on it. A revert brings back the hang on a boot without app_server; desktop shutdowns are unaffected either way. No ABI or on-disk effect.

## How this was tested

Both Tier 1 targets, on Proxmox VMs from a snapshot (rolled back afterwards):
- x86_64 VM: RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 1).
- x86 gcc2 hybrid VM: the same nightly, 32-bit.

On each VM, the registrar was built from main plus this patch (no warnings in the changed file) and installed in a repacked `haiku` package. The headless boot used this file in `/boot/system/settings/user_launch/`:

```
service x-vnd.Haiku-app_server {
	disabled
}
service x-vnd.Be-TRAK {
	disabled
}
service x-vnd.Be-TSKB {
	disabled
}
service x-vnd.Be-POST {
	disabled
}
service x-vnd.Haiku-consoled {
	launch /system/bin/consoled
}
```

Results, the same on both VMs:

| Case | Result |
|---|---|
| Stock registrar, headless, `shutdown -r` | hangs (twice); still up 40 s later, needs a hard reset |
| Patched, desktop, `shutdown -r` | reboots |
| Patched, desktop -> headless reboot | reboots |
| Patched, headless, `shutdown -r`, 3 times | reboots each time |
| Patched, headless, `shutdown` (power off) | VM powers off |

In the headless runs `ps` showed only launch_daemon, the registrar and consoled, with no app_server. Before the fix I checked that the hang also happens without consoled, so it is not consoled's doing.

## Known limits

- This only fixes shutdown. A boot without the app_server still has no supported switch; GUI tools such as `alert` or `hey` exit silently there.

Assisted-by: Claude Opus 5.5
