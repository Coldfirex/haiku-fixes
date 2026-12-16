Howdy!

Thanks for the careful read, and for checking the wait against the data wait at 643-646. I added a "Revert plan" section to the description:

> Revert 87f969a. It changes only `src/system/kernel/fs/fifo.cpp`, and no other change depends on it. Reverting brings back the interleaved reads seen with concurrent readers of one pipe (`stress-ng --pipeherd 4 --verify` failing about 6 of 10 runs), with no API or ABI effect.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
