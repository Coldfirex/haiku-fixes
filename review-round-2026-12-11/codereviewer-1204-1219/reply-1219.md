Howdy! Thanks for the review. The testing section now states the baseline once: both libraries were built from #1205's branch, without and with this commit. The library name libbnetapi.so is correct, though: that is the file's real name (the B is for Be).

The branch is rebased onto the updated #1205 (now 65828ad68d). Re-run on x86_64 and on x86_gcc2 with both compilers: same results. A 1 GiB announcement adds no memory, and a 65 MiB send is refused before anything is written. The 300/300 destroy rounds with the TCP fix also pass with this branch's library.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
