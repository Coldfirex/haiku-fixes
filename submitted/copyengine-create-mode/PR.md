`BCopyEngine` created a file with the default permissions, copied the data and the attributes, and set the permissions of the source only at the end. While a file that only its owner may read was being copied, everyone could open the copy, and it stayed like that if copying it failed.

Now the file is created for its owner only (0600). It gets the permissions of the source at the end, as before.

If the data can't be copied, the partial file is now removed. `BPackageManager` goes on with a download into such a file, which would have stayed readable only by its owner. If only an attribute can't be copied, the file stays, as before, but now it gets the permissions of the source.

What this doesn't cover: copying into a directory where another user may replace entries. They could swap the file while it is being copied.

If a file appears at the destination just before it is created, copying now fails with `B_FILE_EXISTS` instead of writing into that file.

#2096 changes the same function. It also creates the file only if it doesn't exist, and removes it if the data can't be copied. The two fit together, but whichever is merged second needs a small rebase. Haiku has the same code.

The Installer and Tracker have copy code of their own that also creates files with the default permissions. That is not part of this PR, and neither are directories: their attributes are still copied before they get their permissions, the files in them after that.

Size: +26/-9 in CopyEngine.cpp, and a new test.

## Revert plan

Revert the commit. Nothing else depends on it.

## How this was tested

New test `CopyEngineModeTest` (src/tests/kits/storage/testapps): it copies files with the permissions 0600, 0644, and 0755. The attributes are copied after the data and before the permissions are set, so the test looks at the permissions of the copy when the first attribute is copied. Nobody but the owner may have access then. At the end the copy must have the permissions and the data of the source. It also makes an attribute fail for a source with 0600 and one with 0755, and checks the permissions of the copy after that. There is no test for data that can't be copied.

Results in a VM on x86_64 (gcc 15.3) and x86_gcc2h (both compilers), the same on all:

| source | without: while copying / at the end | with: while copying / at the end |
|---|---|---|
| 0600 | 0644 / 0600 | 0600 / 0600 |
| 0644 | 0644 / 0644 | 0600 / 0644 |
| 0755 | 0644 / 0755 | 0600 / 0755 |
| 0600, an attribute fails | 0644 at the end | 0600 at the end |
| 0755, an attribute fails | 0644 at the end | 0755 at the end |

On both I also ran the test with a complete `libbe.so` that has the change (on x86_64 before the last case was added to the test). I did not install that library as the system's own, and did not test a package update with it.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
