# Network preferences: names kept after they are freed

PR: https://github.com/RenkuOS/Source/pull/2479 (opened ready for review 2026-12-29), branch network-prefs-names, head c7e53d44bd, base 204dfb9126, owner "Network preferences audit" session.

## Checked for duplicates (2026-12-29)

The changed files of all open RenkuOS PRs: only #2466 and #1279 touch the network settings, and neither fixes this. dupcheck.ps1 lists nothing. Haiku master keeps the label as a pointer too, but has neither the VPN entries nor the tracking of added interfaces. Merges cleanly with #2466.

## Results

hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h; the application built old and new from the same source, with the installed add-ons. evidence/a-*: old and new, with libroot_debug and with the guarded heap (app.sh). The names and addresses were read from screenshots, which are not kept here.

| | old | new |
|---|---|---|
| VPN names, libroot_debug | garbled or empty | right |
| start with the guarded heap | crash in ServiceListItem::Update() | no crash |
| interface removed and added again, libroot_debug | rows and IPv4 panel without the address | address shown |

A first x86_64 run was void: the application had been linked without its soname, so no add-on was loaded. The results here are from the run after that was fixed.

Reviews: merged agent on Opus (no blockers; the ABI note in the PR was its request), then /code-review (no findings).

dcbeckman confirmed the garbled names and the guarded heap crash, and the fix, on real hardware (2026-12-30, x86_64). They also found that the temporary label came with a27a1adffe (#1734), not 6e39a3c973; checked and corrected in the PR.

## Open

- The VPN entries are top-level items: `NetworkWindow::_ListItemFor()` has no case for `B_NETWORK_SETTINGS_TYPE_VPN`. dcbeckman offered to file an issue, and was asked to.

- The guarded heap shows only the VPN fault on the old build, as it stops there; the interface fault was shown with libroot_debug.
