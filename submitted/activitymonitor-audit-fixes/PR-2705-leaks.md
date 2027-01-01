## Summary

ActivityMonitor mixed up its graph data after a data source was removed, and it leaked memory.

- **Mixed up data:** each data source of a graph has an entry in three lists. Removing a source with the context menu left its entry in one of them, so the sources after it used the history of another source for drawing.
- **Leaks:** the sources and histories of a removed graph, its scales, the old buffer whenever the size of a history changes, the context menu on each right click, and the sources created for a new graph.

R5OS fixed the first part before (c1e510367110, 2026-12-13). This is a separate fix, no code was copied.

## Revert plan

Revert the commit of this pull request. Nothing else depends on it.

## How this was tested

A small test program built from the sources of the app, from `main` and with this change, ran on VMs with x86_64 (2 CPUs) and x86_gcc2h (2 CPUs, both gcc2 and the secondary x86 compiler), hrev60072+4281 (built 2026-12-25). The results were the same everywhere, apart from small differences in memory use. The branch also builds alone without warnings (`-Wall`) with all three compilers. The change was tested together with my other ActivityMonitor pull requests opened at the same time; they do not depend on each other.

| Case | Before | With this change |
|---|---|---|
| Add two sources, remove the first | 1 source, 2 view histories; the remaining source uses the wrong one | 1 source, 1 view history, the right one |
| Change the size of an 80 kB history 1000 times | +80,056 kB | +80 kB |
| Create and delete 100 graphs with two full histories | +32,252 kB | +320 kB |
| Open and close the context menu 3 times | 0 of 3 menus deleted | 3 of 3 deleted |
| Sources of the five default graphs | as expected | the same |

The app itself was also started on x86_64 and its window checked in a screenshot, before the last change to this pull request (the sources of new graphs).

Not tested: the leak of the sources created for a new graph was found by reading the code; only the result of the change was checked (last row).

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
