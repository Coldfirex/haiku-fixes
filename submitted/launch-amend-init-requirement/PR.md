# launch_daemon: don't take an amended job's requirements for a cycle

A file in `/boot/system/settings/launch` that amends a job the system launch data already defines makes the launch_daemon drop that job. For example, a file that changes how the registrar is launched:

```
service x-vnd.Haiku-registrar {
	launch /boot/system/servers/registrar
}
```

With that file, the boot never gets past the splash screen, even though it names the stock registrar's own path.

The cause: `_AddJob()` adds the job's requirements every time it reads the job, so an amended system job lists the `init` target twice. `Job::Init()` records each requirement it walks to find cyclic dependencies, finds `init` already recorded at the second entry and fails with `B_ERROR`. `_InitJobs()` then drops the job silently. Overrides that only disable a job are not affected (disabled jobs are never initialized), and neither is the user session's launch_daemon, which has no `init` target: that is why `user_launch` overrides work.

The fix: `Job::AddRequirement()` ignores a requirement the job already has. That also covers an override that repeats a `requires` line.

What I am unsure about: nothing specific. The cycle check itself is unchanged; a real cycle (A requires B, B requires A) is still caught.

## Found by / Standard / Other systems

- Found by: testing a registrar build from the home folder through a launch override (for #1362). The boot hung even with an unmodified copy of the stock registrar, and then with the stock path itself.
- Standard: none.
- Other systems: systemd drop-ins (`/etc/systemd/system/<unit>.d/*.conf`) amend a unit, and a dependency listed twice is merged, not an error.

## Revert plan

Revert 0364029a05 (one file, `src/servers/launch/Job.cpp`). Nothing depends on it. A revert brings back the dropped job for amended system jobs only; no ABI or on-disk effect.

## How this was tested

x86_64 VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 1). launch_daemon built from the VM's source tree plus this patch (no warnings in `Job.cpp`) and installed in a repacked `haiku` package. Every run started from a snapshot, rolled back afterwards. The override file was `/boot/system/settings/launch/registrar-test`, launching the registrar from a copy in the home folder (`launch /boot/home/hlreg4/registrar`).

Stock launch_daemon, before the fix, one boot each:

| Override `launch` path | Result |
|---|---|
| `/boot/system/servers/registrar` (the stock path) | hangs at the splash screen, no ssh after 3 min |
| a symlink in the home folder to the stock registrar | hangs |
| a copy of the stock registrar in the home folder | hangs |

With this patch:

| Case | Result |
|---|---|
| Stock launch_daemon + override (control, same run) | hangs at the splash screen |
| Patched, no override | boots; `launch_roster list` the same as stock |
| Patched + override | boots to the desktop; `ps` shows the registrar running from the home folder; `launch_roster info x-vnd.haiku-registrar` shows `launch = /boot/home/hlreg4/registrar` and `requires = init` once |
| Patched + override, `shutdown -r` again | reboots, the copy runs again |

32-bit: x86 gcc2 hybrid VM, the same nightly (32-bit), launch_daemon built with gcc2 from the VM's source tree plus this patch (no warnings in `Job.cpp`), the same four runs: the stock control hangs at the splash screen; patched without the override boots with the same job list as stock; patched with the override boots to the desktop with the registrar running from the home folder and `requires = init` listed once; a second `shutdown -r` reboots.

## Known limits

- A job that fails to initialize for another reason (for example a `requires` naming a job or target that does not exist) is still dropped with only a `debug_printf()` line; this change does not make that more visible.

Assisted-by: Claude Opus 5.5
