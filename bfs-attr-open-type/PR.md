Writing to an existing BFS attribute can destroy its type.

`Attribute::Open()` makes the cookie for an attribute that is opened without `O_CREAT`, but never sets its type. The first write then stores whatever was in that memory as the type of the attribute. A program that looks at the type doesn't recognize the attribute any more.

`Open()` now puts the attribute's own type into the cookie. `Attribute::Create()` always did that with the type it's given, so the usual way to write an attribute, `fs_write_attr()`, isn't affected. Neither is opening one with `O_CREAT`. `setxattr()` with `XATTR_REPLACE` is: it opens the attribute without `O_CREAT`. Queries can miss such a file too, because they compare a value by its type.

To see it: write an attribute, open it again with `fs_fopen_attr(fd, name, type, O_WRONLY)`, write a few bytes, and read its type with `fs_stat_attr()`.

Haiku, R5OS and air/OS have the same code. No RenkuOS PR or issue covers this. #2527 changes the same file, but fixes another bug; the two merge cleanly.

## Known limits

- An attribute that already has a wrong type keeps it until it's written with the right one. `checkfs` can't know what the type was.
- The type is taken when the attribute is opened. If another program changes the type before the write, the write puts the old one back. An attribute opened with `O_CREAT` works the same way.

## Revert plan

One commit with one added line, in the BFS add-on. `git revert` brings back the old behaviour. No change to the disk format or to an interface.

## How this was tested

A test program writes an attribute, opens it again without `O_CREAT`, writes to it and checks the type, 200 times each:

- a 20-byte attribute, stored in the inode, then a write of 3 bytes
- a 20,000-byte attribute, stored as a file of its own, then a write of 3 bytes, which moves it into the inode
- a 20,000-byte attribute, then a write of 5,000 bytes, so it stays in its own file

| | without the fix (VMs: hrev60072+4859) | with the fix |
|---|---|---|
| x86_64 | type wrong 600 of 600 times | right 600 of 600 times |
| x86_gcc2h | type wrong 600 of 600 times | right 600 of 600 times |
| laptop, x86_64, NVMe | type wrong 600 of 600 times (hrev60072+4281) | right 600 of 600 times |

With the fix, a 60 second load that writes a string and an int32 attribute to a file and reads the string back found nothing wrong on either VM (1,171 and 1,414 rounds), nor did 5 minutes of it on the laptop (10,388 rounds). `checkfs -c` on the boot volume found no errors after it on any of the three. The laptop build also had the FAT driver from main with #2056 and #2563, and the file cache change of #1772; BFS had only this change. `/code-review` found nothing.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
