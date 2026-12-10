# Expander: do not overflow the name buffer reading the settings

Expander's settings file stores the destination folder's name, preceded by its length. The constructor read the name into a `char[B_FILE_NAME_LENGTH]` on the stack and only checked the length afterwards. A damaged settings file with a long length overflows the stack and crashes Expander at start ("General protection fault").

The fix checks the length before reading. A settings file with a longer name is ignored as a whole, the same as any other unreadable one, and Expander starts with its default settings.

## Revert plan

Revert this commit. No other change depends on it, and the settings format is unchanged.

## How this was tested

All runs were on an x86_64 VM. Stock `main` and this branch were built from the same tree and started with crafted settings files (`exset.sh`; the user's settings were backed up and restored).

| Name length in settings, window position | main | this branch |
|---|---|---|
| 4000, 50,50 | **crash** (General protection fault) | starts with defaults |
| 255 / 256, 50,50 | starts | starts |
| 6, 300,200 | starts at 300,200 | starts at 300,200 |
| 0, 300,200 | starts at 300,200 | starts at 300,200 |

Upstream Haiku (master 91410713bc) has the same code.

Assisted-by: Claude Opus 5.5
