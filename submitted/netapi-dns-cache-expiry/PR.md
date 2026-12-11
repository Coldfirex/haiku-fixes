Title: libbnetapi: NetworkAddressResolver checks for too old cached entries
Branch: netapi-dns-cache-expiry

A cherry-pick of Haiku's fix (haiku commit e6705d2831, reviewed at review.haiku-os.org/c/haiku/+/13525, by Jérôme Duval).

`BNetworkAddressResolver::Resolve()` keeps the last few lookups in a small cache, and a TODO said old entries should be dropped. They never were: a host whose address changed kept resolving to the old address until the program was restarted (StreamRadio hit this). Each cache entry now records when it was made, and an entry older than 60 seconds (`kCacheEntryLifetime`) is removed and looked up again.

The new constant is a static member of `BNetworkAddressResolver` in the public header: one new exported symbol, no change to the class layout.

## Revert plan

Revert bf7c5dc66a. Nothing depends on it; cached lookups are used until the program exits again.

## How this was tested

Built into libbnetapi.so together with the six other libnetapi PRs, and run against the libnetapi audit suite (addresses, resolver, messenger, R5 classes, fuzzer) and the new libnetapi tests on an x86_64 VM and on an x86_gcc2 VM (gcc 2.95.3 and the x86 secondary architecture with gcc 15): all pass. This commit was not tested on its own.

## Known limits

No test for the expiry itself: it needs a host whose address changes while a program keeps running for more than a minute (editing the system hosts file or a name server, then waiting), which a test program can't set up on its own.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
