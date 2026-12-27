# bfs: do not go into a removed index when checking

If an index is removed while a query still uses it, `checkfs` reports errors for every file in that index, although the volume is fine. This makes it check only the index itself.

## What is wrong

The index stays in the list of removed inodes until the query is closed. A check visits these inodes, and went into the index as if it were a directory. Every file with an entry in it was then reported to have the wrong type, blocks that are already set, and, for most indices, a wrong name.

A repair also acted on that:

- It renamed each inode to its key in the index. The names were repaired only when the check got to the actual directories. If it was stopped before, they stayed wrong.
- It tried to remove the entries. That failed, but left `INODE_DONT_FREE_SPACE` set, so the blocks of a file were not freed if it was deleted later.
- An entry of a file that was deleted after the index made the check incomplete, so the bitmap was not repaired at all.

The files themselves were not deleted or changed.

## What changes

`FileSystemVisitor::Next()` no longer opens an index as a directory. The check still counts the blocks of the index as used, and still validates its B+tree. Other removed directories are visited as before.

## Revert plan

Revert the commit. Nothing on disk changes, and nothing else depends on it.

## How this was tested

Change class: file system. Tested in VMs only so far, on file system images; there was no run on real hardware.

The tested build had three independent BFS fixes in it: this one, and the ones for deleted files that are closed during a check, removed indices in a check, and renames into a removed directory. It was compared with `main` (7be645aa65) on the same VMs (x86_64 and x86_gcc2h), and the checksums of the loaded files were compared with the build before each run.

The test holds an index of each type (string, int32, int64, float, double, and the size index) with a query, removes it, and runs a check and a repair. The controls do the same without the query, and with other removed directories.

| The same on x86_64 and x86_gcc2h, 405 results each | `main` | This change |
|---|---|---|
| Wrong with a removed index in use | 52 | 0 |
| Wrong controls | 0 | 0 |

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm
