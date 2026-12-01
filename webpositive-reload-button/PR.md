# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: WebPositive: reload button

Target: RenkuOS/Source `main`. One commit.
Branch: Coldfirex/Source `webpositive-reload-button`.

WebPositive's toolbar had no way to reload a page; only View > Reload and
F5 did. The Stop button now shows a reload arrow and reloads the page
whenever nothing is loading, and turns back into Stop while a page loads,
as in other browsers. The toolbar keeps the same buttons and width.

While doing this: the Stop button stayed disabled during most loads.
WebKit reports "can stop" only when a tab's notifications are resent (when
a tab is opened or switched to), not when a load starts. The button now
also follows the loading progress and load failures, which WebKit does
report.

The new `kActionReload` icon is drawn in the style of the Back and Forward
icons, at the same size as the Stop icon.

## How this was tested

Proxmox/QEMU VM, x86_64, WebPositive built from this branch, with a local
web server that answers after 8 seconds.

- While a page loads, the button shows Stop; once loaded, Reload.
- After a failed load ("Could not connect to server"), Reload.
- The toolbar does not move when the icon changes.
- TO CONFIRM BY HAND before submitting (could not be scripted): clicking
  Reload reloads the page, clicking Stop during a load stops it, and
  switching between a loading and a loaded tab shows the right icon.
