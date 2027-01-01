# vm-anon-cache-init: crash when a VM cache can't be set up for lack of memory

PR: RenkuOS/Source 2782 (draft). Owner perf-scaling (4b00da). Branch vm-anon-cache-init = 8f9d5edfad, one commit on main e6c9090206.

- Searched 2027-01-01: no RenkuOS PR or issue for it; Haiku, R5OS and air/OS have the same code in VMAnonymousCache.
- Review 2027-01-01 of the first version (f01e4a57ad): the reference count stays 1 after a failed VMCache::Init(), so ~VMCache() still panics on its assertion. Fixed in 8f9d5edfad; not reviewed again yet.
- 2027-01-01 09:37: low-memory stress-ng run on x86_64 with the first version hit that assertion without any forced failure (evidence/first-version-panic.txt).
- Test: aci2-base (main d3639d9006 + test-only forced failure), aci2-old (+ first version), aci2-fix (+ this version); x86_64 started, x86_gcc2h queued. No results yet.
- Open: test results on both, real hardware, re-review of the change, /code-review once, dupcheck again before ready. High-risk path: two approvals.
