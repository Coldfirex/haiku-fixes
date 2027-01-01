# ActivityMonitor: audit fixes, five independent pull requests

Owner "Audit - Activity Monitor". All five were opened ready for review on 2027-01-01, each with one commit on main a9d43d758f.

| PR | Branch | Head | Content |
|---|---|---|---|
| [2705](https://github.com/RenkuOS/Source/pull/2705) | activitymonitor-leaks | ad5771690e | histories mixed up after removing a data source, leaks |
| [2706](https://github.com/RenkuOS/Source/pull/2706) | activitymonitor-rates | 8be0769a42 | network and page fault rates when a counter gets smaller |
| [2707](https://github.com/RenkuOS/Source/pull/2707) | activitymonitor-windows | 86c84dc831 | settings window modal for the whole desktop, media node count, label with one CPU |
| [2708](https://github.com/RenkuOS/Source/pull/2708) | activitymonitor-graph | 40d7957f5d | zoom overflow, order with many CPUs, empty range, CPU speed scale, failed sensor |
| [2709](https://github.com/RenkuOS/Source/pull/2709) | activitymonitor-settings | 0523a9aa14 | settings file emptied too early, colors saved under translated names |

## Checked for duplicates (2027-01-01)

No RenkuOS PR or issue for these. haiku/haiku and AirOS: none. R5OS fixed two parts first (c1e510367110, 2026-12-13): the view history of a removed source and the empty value range. These are our own fixes, and #2705 and #2708 credit R5OS. The drafts #1242 and #1245 (HiDPI) change nearby lines of ActivityWindow.cpp: #2709 or they will need a small rebase.

## Done

- test/: programs built from the app's own sources, run on main and on all five branches merged, hrev60072+4281 (built 2026-12-25), x86_64 and x86_gcc2h (gcc2 and secondary x86). Each tested bug shows on main and is gone with the fixes. Logs: evidence/.
- Each branch compiled alone with -Wall on all three compilers, no warnings.
- The app itself on x86_64: settings window feel before and after (before the last change to #2705).
- Review: renkuos-code-reviewer, no blockers. Its findings are fixed (leak of the sources of a new graph, wording), then the changes were reviewed again and the tests repeated on all three compilers.
- The first version of test2.cpp had no parent view and crashed when the legend was drawn (a mistake of the test, main and fixed code alike). It now has one and also draws the gap. That version ran on x86_64 only; the x86_gcc2h log is from the version before.

## Open

- Reviews and CI.
- Not tested: a real sensor that fails, removing a real network interface, a real computer with one CPU or with CPUs of different speeds.
- Known limit of #2707: with "Always on top", clicking the main window puts it in front of the settings window.

## Seen, not changed

- The refresh interval read from the settings is not checked.
- _DrawHistory() returns with the offscreen bitmap locked if the graph is 10 pixels wide or less (by reading; R5OS fixed it).
- Temperature sensors are read while the list of sources is locked, so a slow sensor can block the window (by reading).
