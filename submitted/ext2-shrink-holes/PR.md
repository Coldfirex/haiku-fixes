Shortening a file with a hole on an ext4 volume could remove blocks that the file should keep, without an error. Removing such a file never ended, and blocked the volume.

Needs #2344 first, and is a draft until that is merged. #2337 and #2340, which it also needed, are merged now, and this branch is rebased on them without other changes.

## What is wrong

`ExtentStream::Shrink()` counted the blocks it removed, and compared this with the size of the file. It did not look at the position of the extents. With a hole, the file has fewer blocks than its size says:

- If the file is shortened, too many blocks are removed at its end.
- If the file is removed, all extents are gone before the count is reached. The loop then never ends, with the transaction still open.

The same happens with extents that were stored with a length of 0, see #2337.

## What changes

- The logical position of each extent decides what is removed, and only blocks that were really freed are counted.
- Extents with a length of 0 are dropped, but their blocks are not freed. This is logged, and `e2fsck` can free them. If the file should keep a part of such an extent, an error is returned and the extent is kept: it is the only record of where the data is, and `e2fsck` would remove it.

A file can end in a hole after this. Appending to such a file needs #2340 and #2344.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: high-risk path (file system, write path). It needs two approvals, a run on real hardware and a stress run. It was tested in VMs and on a laptop, on file system images. The first stress run on the laptop, without #2402, had wrong files. The second one, with #2402 and #2394, had none, see below.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| 20 files with 10 blocks, a hole of 2, and 18 blocks, shortened to 5 blocks: right files after the next mount | 0 of 20 | 20 of 20 | 20 of 20 |
| Remove a file with a hole | does not end | removed | removed |
| Shorten a file to a size before an extent with a length of 0 | does not end | right, 5 of 5 blocks left | right, 5 of 5 blocks left |
| Shorten a file to a size inside such an extent | size changed, no error (`main` already returns an error here since a5d5642a6c0, by reading) | error, extent kept | error, extent kept |

`main` without this change (7be645aa65, x86_64) was tested with the first case, too: 0 of 20 files were right.

Laptop (x86_64, real hardware, 2026-12-30): both #2344 and #2347 on `main` (fd9e626584), together with other ext2 fixes that are not submitted yet. The checksums of the loaded files were compared with the build. Files were shortened to a size inside a hole and to the end of a block in a hole, and data was appended after it; the files were right after the next mount (these are part of 15 checks of files with holes, all right). The cases of the table were not repeated there. `e2fsck` found no errors on the images of these tests.

Stress run on the same laptop, with ext3 and ext4 images: `stress-ng` with the `dir`, `rename`, `metamix` and `hdd` tests, no panic. 41 checks were right and 5 were wrong: after `hdd` and `metamix`, new files had other contents after the next mount. The same happens in this test without #2402, which was not in this build, and did not happen in an earlier laptop run with it. That is the likely cause; the files themselves were not examined. `e2fsck` found unconnected directories on the two stress images, which #2394 is about. In the `dir` rounds, `mkdir()` failed with "Invalid Argument"; they are not counted above. That is a separate bug, its fix is not submitted yet.

The stress run was repeated on x86_64 and x86_gcc2h VMs with and without #2402 and #2394 (2026-12-30, `main` 710fed69985). Both builds had #2344, #2347 and other ext2 fixes that are not submitted yet, so this does not show what this change does alone. The checksums of the loaded files were compared with the build before each run. No run in the table had a panic.

| | without #2402 and #2394 | with #2402 and #2394 |
|---|---|---|
| x86_64 | 42 checks right, 4 wrong, 3 not counted | 47 right, 0 wrong, 2 not counted |
| x86_gcc2h | 43 right, 3 wrong, 3 not counted | 47 right, 0 wrong, 2 not counted |
| `e2fsck` on the ext3 and the ext4 image | unconnected directories on both, on each system | no errors, on each system |

All wrong checks were new files after `hdd` or `metamix`, as on the laptop. The checks that are not counted are `dir` rounds in which `mkdir()` or creating the new files failed. The tests of files with holes, mappings and fragmented files passed on both systems with #2402 and #2394 (33 of 33 checks each).

Laptop again, with #2402 and #2394 (2026-12-30, `main` 710fed69985 with #2344, #2347 and other ext2 fixes that are not submitted yet; the checksums of the loaded files were compared with the build): in the same stress run 47 checks were right and 0 wrong, without a panic. 2 checks after `dir` are not counted, for the reason above. The tests of files with holes, mappings and fragmented files passed again (33 of 33), and `e2fsck` found no errors on all 6 images.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
