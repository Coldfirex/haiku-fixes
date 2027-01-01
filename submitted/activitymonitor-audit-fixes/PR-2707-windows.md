## Summary

- **Settings window:** with "Always on top", the settings window became modal for all applications, so nothing else on the desktop could be used until it was closed. It also stayed modal after turning the option off. It now floats above all applications instead, and gets its normal feel back.
- **Media nodes:** the media server sends all existing nodes for each request to watch it, and ActivityMonitor counted them each time. A message with several nodes was counted as one. Every node is now counted once.
- **One CPU:** the CPU speed was called "CPU usage" on a computer with one CPU.
- **Debug output:** unknown messages are no longer printed.

## Revert plan

Revert the commit of this pull request. Nothing else depends on it.

## How this was tested

A small test program built from the sources of the app, from `main` and with this change, ran on VMs with x86_64 (2 CPUs) and x86_gcc2h (2 CPUs, both gcc2 and the secondary x86 compiler), hrev60072+4281 (built 2026-12-25). The results were the same everywhere, apart from small differences in memory use. The branch also builds alone without warnings (`-Wall`) with all three compilers. The change was tested together with my other ActivityMonitor pull requests opened at the same time; they do not depend on each other.

| Case | Before | With this change |
|---|---|---|
| Settings window with "Always on top" | modal for all applications | floats above all applications |
| After turning it off | still modal | normal again (floats above the app only) |
| Media nodes, 2 in the system | 6 | 2 |
| Three nodes added in one message, then removed | +1, -1 | +3, -3 |
| Label of the CPU speed with one CPU (simulated) | CPU usage | CPU speed |

In the app itself on x86_64, the settings window had the same feels, and a screenshot shows it above the main window.

Known limits: with "Always on top", clicking the main window now puts it in front of the settings window if they overlap. The modal window did not allow that.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
