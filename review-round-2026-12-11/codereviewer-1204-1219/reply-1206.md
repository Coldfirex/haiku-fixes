Howdy! Thanks for the review. Both fixed (force-pushed as 87d822b352):

- <stddef.h> is now in alphabetical order.
- Equals() compares at most Length() bytes. NetworkAddressBoundsTest gained a case for it: two heap-allocated addresses with ss_len 255 written through the writable sockaddr, so the guarded heap catches any read past the storage.

Re-run with each library built from main alone or from this branch alone, under the guarded heap: all 21 checks pass on x86_64 and on x86_gcc2 with both compilers. Main still fails at the first Unflatten() case and is killed.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
