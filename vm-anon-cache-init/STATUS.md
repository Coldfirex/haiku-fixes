# vm-anon-cache-init: crash when a VM cache can't be set up for lack of memory

PR: RenkuOS/Source 2782 (draft). Owner perf-scaling (4b00da). Branch vm-anon-cache-init = 8f9d5edfad, one commit on main e6c9090206.

- Searched 2027-01-01: no RenkuOS PR or issue for it; Haiku, R5OS and air/OS have the same code in VMAnonymousCache.
- Review 2027-01-01 of the first version (f01e4a57ad): the reference count stays 1 after a failed VMCache::Init(), so ~VMCache() still panics on its assertion. Fixed in 8f9d5edfad; not reviewed again yet.
- 2027-01-01 09:37: low-memory stress-ng run on x86_64 with the first version hit that assertion without any forced failure (evidence/first-version-panic.txt).
- Test: aci2-base (main d3639d9006 + test-only forced failure), aci2-old (+ first version), aci2-fix (+ this version).
- 2027-01-01 first run, NOT counted for the fix: the test program was called "cachefail", the name that triggers the forced failure, so it could not even start. Main panicked on both architectures (General Protection on x86_64, page fault at 0xccccccd4 on 32-bit) and the first version on the reference count assertion, but the "passes" of this version prove little and the file case was never reached. Renamed to cftest, running again since 10:45 on x86_64 and x86_gcc2h; a stage counts only if the program printed its counts.
- Open: test results on both, real hardware, re-review of the change, /code-review once, dupcheck again before ready. High-risk path: two approvals.
