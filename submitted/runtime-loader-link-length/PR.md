When the runtime_loader finds a library or an add-on in a search path and it is a symlink, it reads the link itself, to know where the file is. Two sizes were wrong there (`try_open_executable()`):

- For a relative link, `strlcpy()` got the size of the buffer plus the length of the path so far, instead of minus. A long link in a directory with a long name was written past the end of the buffer, which is on the stack.
- The link was terminated at the length that `_kern_read_link()` returned. That is the length of the whole link, which can be larger than the buffer (up to 4095 bytes on ext2, for example).

Now such a link is skipped, and the search goes on with the next directory. The other links work as before. That includes directories given as `%A` or `$ORIGIN`: the space that is left after replacing those is now counted separately from the size of the buffer.

It also counts one more character when no directory is given, since the name is written one byte further in there. A name of `PATH_MAX - 1` bytes went one byte too far.

This is ported from air/OS, airos-works/haiku 9abe7bbba4 by jmgasper (MIT). I left out one part of it: with an empty entry in the search path, that commit writes the name to the start of the buffer, so the current directory is searched. That changes what `LIBRARY_PATH` means, so it should be a decision of its own.

Haiku has the same code.

Size: +21/-14 in the runtime_loader, and a new test.

## Revert plan

Revert the commit. Nothing else depends on it, and there is no change of an interface or a file format.

## How this was tested

New test `long_link_test` (src/tests/system/runtime_loader): it loads a library through relative links that fit (300 bytes, and the longest one possible), and through ones that don't (one byte more, and 1000 bytes). The first ones must be loaded, and the others must fail without a crash. It does this with a directory in `LIBRARY_PATH`, and with `%A`, the directory of the program.

Results in a VM. "Crash" means that the program loading the library was killed:

| relative link | x86_64 without | x86_64 with | x86_gcc2h without | x86_gcc2h with |
|---|---|---|---|---|
| 300 bytes, and the longest that fits (496) | loaded | loaded | loaded | loaded |
| 497 bytes, one too many | not loaded | not loaded | crash | not loaded |
| 1000 bytes | crash | not loaded | crash | not loaded |

It was the same with `%A`. For the run with the change, I installed the new runtime_loader, restarted, and checked that it was the one in use. The system started normally, and bash, git, and g++ (15.3 on both, and also 2.95 on x86_gcc2h) worked.

On real hardware (Dell XPS 15 9560, x86_64), I installed a runtime_loader built from build 4281 with this change, restarted, and checked by md5 that it was the one in use. The system started normally, and the 10 cases gave the same results as in the VM. Then it ran for 30 minutes with 12 GB of memory in use by stress-ng and compiling at the same time:

- about 188,000 program starts (git, g++, curl, perl, bash, and others), none failed
- the new test 9,166 times, none failed
- 29 builds of the runtime_loader and the parts of libroot it needs, none failed
- no panic and no crashed program in the syslog

Not done: a run on real hardware with x86_gcc2h, which was only tested in the VM.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

