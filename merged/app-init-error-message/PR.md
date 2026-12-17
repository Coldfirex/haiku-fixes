# BApplication: say why the constructor failed, and exit with an error

When the `BApplication` constructor fails and the caller passed no error pointer, as almost every application does, it called `exit(0)`: the program ended without a word and with a status that means success. Without an app_server (a headless boot, or a remote shell before the desktop is up) that is every GUI program, including command line tools such as `hey`, `version`, `clipboard`, `setvolume` and `screenmode`, which scripts run and check.

Now it prints the program name, what failed and the error to stderr, and exits with status 1:

```
$ version /boot/system/apps/StyledEdit
version: could not connect to the app_server: Bad port ID
$ echo $?
1
```

Two things stay as they were:
- A second instance of a single launch application still exits quietly with 0. It reaches the same `exit()`, with `B_ALREADY_RUNNING`, after handing its arguments to the running instance, so it is not a failure.
- Callers that pass an error pointer still get the error and decide themselves.

What I am unsure about: the exit status changes from 0 to 1 for every failed construction. I could not think of a caller that relies on 0 there, but it is a visible behaviour change of a public class, so I am calling it out.

## Found by / Standard / Other systems

- Found by: testing a headless boot (app_server disabled through a `user_launch` override, see #1362): every GUI tool returned at once, printed nothing and exited 0.
- Standard: none for `BApplication`; POSIX shell conventions treat a non-zero status as failure.
- Other systems: GTK's `gtk_init()` prints "cannot open display" and exits with status 1; Qt's `QGuiApplication` prints "could not connect to display" and aborts.

## Revert plan

Revert add343e5d8 (one file, `src/kits/app/Application.cpp`). Nothing depends on it. A revert brings back the silent `exit(0)`; no ABI change (no header or exported symbol touched).

## How this was tested

`libbe.so` built from each VM's source tree plus this patch (no warnings in `Application.cpp`) and loaded through `LIBRARY_PATH` for the commands under test only, next to the same commands with the stock `libbe.so`. A small test program (`apptest`: constructs a `BApplication`; `badsig` uses an invalid signature to force an init error; a copy marked `B_SINGLE_LAUNCH` started while another stays registered checks the already-running path) was built for each architecture. The headless runs were one reboot with the app_server, Tracker and Deskbar disabled, from a snapshot that was rolled back afterwards.

VMs: x86_64, and x86 gcc2 hybrid with the gcc2 primary and x86 secondary architecture, both RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 1).

The same results on all three (x86_64, x86_gcc2, x86):

| Case | Stock libbe | Patched libbe |
|---|---|---|
| Headless: `apptest` | exit 0, no output | exit 1, `could not connect to the app_server: Bad port ID` |
| Headless: `version`, `hey`, `clipboard`, `setvolume`, `screenmode` (x86_64, gcc2) | exit 0, no output | exit 1, `<tool>: could not connect to the app_server: Bad port ID` |
| Desktop or headless: `apptest badsig` | exit 0 | exit 1, `could not initialize the application: Invalid Argument` |
| Desktop: `apptest` | exit 0, constructs | exit 0, constructs |
| Desktop: second `apptest` while one runs (single launch) | exit 0, quiet | exit 0, quiet |
| Desktop: `version`, `hey`, `clipboard`, `setvolume`, `screenmode` (x86_64, gcc2) | normal output | the same output and exit status |

## Known limits

- `hey`, `clipboard`, `version` and `setvolume` do not actually need the app_server; they fail without it only because a plain `BApplication` always connects. Making them work headless is a separate change per tool.
- Starting Deskbar a second time with the test library could not be checked: the VMs' source trees are older than the installed system, and the installed `libtracker.so` needs a `BMessage::Unflatten()` overload that the test `libbe.so` lacks. The single launch path is covered by `apptest`.

Assisted-by: Claude Opus 5.5
