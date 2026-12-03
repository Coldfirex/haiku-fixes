# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: WebPositive: save browsing history less often and safely

Target: RenkuOS/Source `main`. One commit.
Branch: Coldfirex/Source `webpositive-history-save`.

WebPositive rewrote its whole browsing history file on every page load
and every redirect, from the browser window's thread, and it emptied the
file before writing it. With a week of history that is a lot of disk
writing while the window can't redraw, and a crash at the wrong moment
left an empty history.

- History changes are now saved at most once every 5 seconds, from the
  application thread. Anything still unsaved is written on quit.
- The file is written to a temporary file and renamed into place, so a
  crash during the save keeps the previous history.
- Revisited pages are found with a hash lookup instead of a scan of the
  whole list.

While doing this: starting WebPositive again while it is already running
(for example from Terminal, with a URL) starts a short-lived process that
hands the URL to the running browser and exits. On exit it saved its
empty, never-loaded history over the real one. The running browser
normally overwrote it again right away, which hid the problem. The
history is now only saved on exit if there are unsaved changes.

## How this was tested

Proxmox/QEMU VM, x86_64, WebPositive built from this branch.

- Five pages opened 0.6 s apart: the history file was written once,
  about 5 seconds later, with all of them. Before: written after every
  page, and briefly empty each time.
- A page opened and the browser quit within 5 seconds: the page is in
  the history.
- No temporary file is left behind.
- Builds with -Werror; also type-checked as 32-bit x86.
