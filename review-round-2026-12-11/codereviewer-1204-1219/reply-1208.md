Howdy! Thanks for the review. Agreed, and fixed (force-pushed as 48e0839238): the brackets are now removed only when the host contains a ':', so only IPv6 literals lose them, as RFC 3986 allows. NetworkAddressBracketTest now also checks that "[127.0.0.1]" and "[127.0.0.1]:8080" are refused.

Re-run with each library built from main alone or from this branch alone: everything passes on x86_64 and on x86_gcc2 with both compilers. Main still has its 6 failures. The new refusal cases pass on main too, since it refuses every bracketed form.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
