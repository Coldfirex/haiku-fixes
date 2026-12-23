<!-- POSTED 2026-12-19 as #1710, branch bfs-small-data-space f7bca2d9da. -->
Title: bfs: move several attributes out of the inode when one is not enough

A file with many small attributes can't be renamed to a long name on BFS: `rename()` fails with "General system error", although the disk has plenty of space.

The new name has to fit into the inode, next to the small attributes that BFS keeps there. When it doesn't, `_MakeSpaceForSmallData()` moves attributes out into attribute files. It only looked for one attribute that is at least as big as the space needed, and gave up when there was none, although its loop was written to move more than one. With twenty attributes of 100 bytes, a 200-character name can't be made room for.

Now it moves the first attribute that is big enough, or else the largest one, and goes on until there is room. Before it moves anything it checks that moving all attributes that may be moved would be enough; if not, it returns `B_DEVICE_FULL` and the inode stays as it was. The two callers pass the error on instead of turning it into `B_ERROR`. Only a rename can get there (`SetName()` is the only caller that asks for room to be made).

The error path had a slip as well: if writing the new attribute file failed, it removed the attribute named like the one being added, instead of the one it had just created.

Haiku has the same code.

## Revert plan

Revert the commit. Nothing depends on it; such renames then fail again as before.

## How this was tested

A fresh BFS volume (2048-byte blocks) on a scratch disk. Files with 20 × 100, 40 × 30, 12 × 120 and 60 × 10 bytes of string attributes are renamed to a 200-character new name; then the content and every attribute value are checked, the volume is remounted, and they are renamed back and checked again. A soak follows: files with random sets of 1–50 attributes of 1–120 bytes, renamed between short and long names and checked after every rename. Then `checkfs -c`. BFS from main 76688df9fd with and without the commit (BFS is unchanged between that and the current main), md5 of the loaded file checked after each restart, on the installed nightly hrev60072+2732 (laptop: hrev60072+3092).

| | Without the change | With the change |
|---|---|---|
| x86_64 | 3 of the 4 files can't be renamed ("General system error"; file and attributes unchanged); the one with a 120-byte attribute can. Soak: stopped after 21 failed renames | all 4 renamed, all values right, also after remount and renaming back. Soak: 0 failures |
| x86 gcc2 | the same 3 of 4 fail; soak stopped after 21 failures | all 4 renamed and checked; soak: 0 failures |

- `checkfs -c` after every run, with and without the change: no blocks lost or used twice.
- Longer soak, x86 gcc2 (spinning disk): 1 hour, 0 failures, `checkfs -c` clean.
- Real hardware, x86_64 laptop, BFS on a USB disk: all 4 renamed and checked, also after remount; soak 15 minutes, 625 renames, 0 failures; `checkfs -c` clean; no panics.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
