Howdy! Thanks for the review. I re-ran NetworkAddressPrefixTest against libbnetapi.so built from main (ba4356ca6d) and from main plus only this commit. The results match the first run: 9 failures on main, and a pass with this change, on x86_64 and on x86_gcc2 with both compilers. The description now says so. No code change.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
