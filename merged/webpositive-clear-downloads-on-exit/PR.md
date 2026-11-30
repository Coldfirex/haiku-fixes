# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: WebPositive: add an option to remove finished downloads on exit

Target: RenkuOS/Source `main`. One commit, `src/apps/webpositive/` only.

Add a "Remove finished downloads on exit" check box to the settings
window. It is off by default, so the download list is kept as before.

When it is on, BrowserApp::QuitRequested() removes the finished
downloads through the same path as the "Remove finished" button of the
downloads window, which also saves the list. Downloads still in progress
are kept.

The removal happens after every point where quitting can still be
cancelled (the downloads-in-progress alert and each window's
QuitRequested()), so cancelling a quit never clears the list.

## How this was tested

Proxmox/QEMU VM, x86_64. Each run started WebPositive with a download list
holding one finished and one unfinished entry, then quit it:

- Unpatched: both entries kept.
- Patched, option never set (default) or off: both entries kept.
- Patched, option on: the finished entry was removed, the unfinished one kept.
- Patched, box ticked in the Settings window and applied: the setting was
  saved and the finished entry removed on quit.
- Patched, option on, a download still in progress at quit: the
  confirmation alert appears; after choosing Quit and restarting, the
  interrupted download is still listed, with Restart and Remove.
