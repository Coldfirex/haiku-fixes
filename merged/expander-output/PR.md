# Expander: read the command's output as fast as it comes

`ExpanderThread` read at most 50 lines of the command's output, then slept 100 ms. Expander therefore could not show more than 500 lines a second, and large archives took several times longer than the command itself: a zip of 20,000 files took 42 s in Expander, against 13 s for unzip alone.

The fix:
- reads all the output that is available;
- still sends it to the window in messages of up to 50 lines;
- sleeps only when there was none.

Error lines are still read one at a time, because each one can stop the command for an alert or a password prompt.

## Revert plan

Revert this commit. No other change depends on it.

## How this was tested

All runs were on an x86_64 VM. Stock `main` and this branch were built from the same tree. Each expanded a zip of 20,000 small files into a folder, scripted with `exout.sh`.

| Test | main | this branch |
|---|---|---|
| 20,000-file zip, 2 runs (including 2 s start) | 42.3 s, 42.3 s | 19.5 s, 19.2 s |
| Files expanded | 20000 | 20000 |
| Password-protected zip | password prompt shown | password prompt shown |

For comparison, `unzip` alone with its listing sent to /dev/null took 13.3 s.

Upstream Haiku (master 91410713bc) has the same code.

Assisted-by: Claude Opus 5.5
