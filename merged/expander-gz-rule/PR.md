# Expander: expand .gz and .bz2 into the destination folder (from Haiku)

This brings in Haiku commit bf3938dd4a by Philippe Houdoin, unchanged (Haiku tickets #19935 and #7800; reviewed at https://review.haiku-os.org/c/haiku/+/11872).

The `.gz` and `.bz2` rules had three problems:
- **Command injection.** They worked out the output name with `` `echo %s | sed …` ``. The file name is escaped for double quotes, but inside backticks the shell removes the backslash before `$` again. A file named `x$(touch PWNED).gz` ran `touch PWNED` when it was expanded.
- **Wrong folder.** The output was written next to the archive instead of into the destination folder chosen in Expander.
- **Spaces.** A destination path with spaces got nothing.

The upstream change adds placeholders such as `%input_basename_noext%`, `%output_dir%` and `%output_file%`. Expander fills these in itself, quoted, so no shell pipeline is needed.

## Revert plan

Revert this commit. The `.gz` and `.bz2` rules go back to expanding next to the archive.

## How this was tested

All runs were on an x86_64 VM. Stock `main` and this branch were built from the same tree. Each archive was expanded into a destination folder by scripting Expander's Expand button (`exfix.sh`).

| Test | main | this branch |
|---|---|---|
| `x$(touch PWNED).gz` → dest | **`PWNED` created** in dest; nothing expanded | no `PWNED`; dest has `x$(touch PWNED)` |
| `a.gz`, `b.bz2` → dest | dest empty; `a` and `b` written next to the archives | dest has `a`, `b` containing "hello" |
| `gz test/my file.gz` → `sp dest` | `sp dest` empty | `sp dest/my file` |
| `t.tar.gz` → dest (unchanged rule) | `t` | `t` |

Assisted-by: Claude Opus 5.5
