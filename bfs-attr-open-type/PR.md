Draft: the runs with the fix are still going.

Writing to an existing BFS attribute can destroy its type.

`Attribute::Open()` makes the cookie for an attribute that is opened without `O_CREAT`, but never sets its type. The first write then stores whatever was in that memory as the type of the attribute. The data itself is written correctly, but a program that looks at the type doesn't recognize the attribute any more.

`Open()` now puts the attribute's own type into the cookie. `Attribute::Create()` always did that with the type it's given, so the usual way to write an attribute, `fs_write_attr()`, isn't affected. Neither is opening one with `O_CREAT`.

To see it: write an attribute, open it again with `fs_fopen_attr(fd, name, type, O_WRONLY)`, write a few bytes, and read its type with `fs_stat_attr()`.

Haiku, R5OS and air/OS have the same code. No RenkuOS PR or issue covers this. #2527 changes the same file, but fixes another bug; the two merge cleanly.

## Known limits

- An attribute that already has a wrong type keeps it until it's written with the right one. `checkfs` can't know what the type was.

## Revert plan

One commit with one added line, in the BFS add-on. `git revert` brings back the old behaviour. No change to the disk format or to an interface.

## How this was tested

A test program writes an attribute, opens it again without `O_CREAT`, writes 3 bytes and checks the type: 200 times with a 20-byte attribute (stored in the inode) and 200 times with a 20,000-byte one (stored as a file of its own).

| VM | without the fix (hrev60072+4859) | with the fix |
|---|---|---|
| x86_64 | type wrong 400 of 400 times | running |
| x86_gcc2h | type wrong 400 of 400 times | running |

**Still missing:** the runs with the fix, a short load that writes and reads attributes, `checkfs`, and a run on real hardware.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
