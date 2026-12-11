Title: libbnetapi: NetworkAddressResolver checks for too old cached entries
Branch: netapi-dns-cache-expiry

fix a TODO, tested with StreamRadio

Problem discovered via jmgasper

Change-Id: I6fbdd2ee890f1001176ac4dd86b29f609d97514e Reviewed-on: https://review.haiku-os.org/c/haiku/+/13525 Reviewed-by: Jérôme Duval <jerome.duval@gmail.com>

(cherry picked from haiku commit e6705d2831, master 91410713bc)

Assisted-by: Claude Opus 5.5 Signed-off-by: Alan Shearer <sakison@gmail.com>

A cherry-pick of Haiku's fix, reviewed there (review.haiku-os.org/c/haiku/+/13525): cached host entries older than their time to live are looked up again instead of being used for ever.

## Revert plan

Revert bf7c5dc66a. Nothing depends on it; cached entries are used for ever again.

## How this was tested

Built into the combined libnetapi library described above (all seven branches), which passes all the new libnetapi tests and the audit suite (addresses, resolver, messenger, R5 classes, fuzzer) on x86_64 and on x86_gcc2 with both compilers. This commit was not tested on its own.

## Known limits

No test for the expiry itself: it needs a host whose address changes while a program keeps running past the cache lifetime (editing the system hosts file or a name server, then waiting), which a program can't set up on its own.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
