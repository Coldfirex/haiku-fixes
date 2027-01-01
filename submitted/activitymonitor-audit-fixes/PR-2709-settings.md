## Summary

- **Lost settings:** ActivityMonitor emptied its settings file before collecting the new settings. If collecting them failed, all settings were gone. It now opens the file only when everything is ready.
- **Colors and language:** the colors of the graphs were saved under the translated names of the data sources, so they were lost after changing the language. They are now saved under the internal names. Colors saved by older versions are still read if the language has not changed.
- **Similar names:** two data sources whose names are the same in a translation were taken for one. They are now told apart by their internal names.

Related: the drafts #1242 and #1245 (HiDPI) change nearby lines of `ActivityWindow.cpp`, so one side will need a small rebase.

## Revert plan

Revert the commit of this pull request. Nothing else depends on it. After a revert, colors saved with this change are only found if the names are not translated (English); otherwise the default colors are used.

## How this was tested

A small test program built from the sources of the app, from `main` and with this change, ran on VMs with x86_64 (2 CPUs) and x86_gcc2h (2 CPUs, both gcc2 and the secondary x86 compiler), hrev60072+4281 (built 2026-12-25). The results were the same everywhere, apart from small differences in memory use. The branch also builds alone without warnings (`-Wall`) with all three compilers. The change was tested together with my other ActivityMonitor pull requests opened at the same time; they do not depend on each other.

| Case | Before | With this change |
|---|---|---|
| Saving one graph fails (simulated) | settings file is empty | the old settings are kept |
| Saving works | complete | complete |
| Color saved by an older version, same language | read (from the code, not run) | read |
| Name used to save a color | translated | internal |
| Two sources with the same translated name | taken for one | told apart |

Known limits: if the disk is full while the file is written, the settings can still be lost, as before.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
