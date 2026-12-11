# StyledEdit: fix message leaks and an uninitialized flag

**Leaks:**
- `StyledEditView::_UpdateStatus()` runs after every insertion, deletion and selection change. Each time, it allocates a `BMessage` and never deletes it; `SendMessage()` sends a copy. 50,000 selection changes grow StyledEdit from 14.6 MB to 31.8 MB. The fix uses a message on the stack.
- `RefsReceived()` leaks the line/selection message for each file opened at a position. `OpenDocument()` only posts a copy.
- `SearchAllWindows()` leaks its message as well.

**Other bugs fixed:**
- `SearchAllWindows()` started at `CountWindows()`, one past the last window. It now starts at the last window and skips windows that are not documents (the file panels).
- "Replace all" read the `"allwindows"` flag into an uninitialized `bool`. The message `SearchAllWindows()` forwards to each window does not have that flag, so a window could forward it again. It now defaults to false (`GetBool("allwindows", false)`).

## Revert plan

Revert this commit. No other change depends on it.

## How this was tested

All runs were on an x86_64 VM. Stock `main` was compared with this branch, both built from the same tree, using the scripts attached in the hf folder (`stfix.sh`, `stfunc.sh`, `stsend.cpp`).

| Test | main | this branch |
|---|---|---|
| RAM after 1000 / 50000 more `SelectAll` | 14.6 MB / 31.8 MB | 14.3 MB / 14.3 MB |
| Replace all in all windows (two documents), saved | "bar a", "bar b" | "bar a", "bar b" |
| Find through the Find window, cut, saved | "  b" | "  b" |

Upstream Haiku (master 91410713bc) has the same code.

Assisted-by: Claude Opus 5.5
