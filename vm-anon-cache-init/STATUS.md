# vm-anon-cache-init: crash when an anonymous cache can't be set up for lack of memory

PR: RenkuOS/Source 2782 (draft). Owner perf-scaling (4b00da). Branch vm-anon-cache-init = f01e4a57ad, one commit on main e6c9090206.

- Searched 2027-01-01: no RenkuOS PR or issue for it; Haiku, R5OS and air/OS have the same code in VMAnonymousCache.
- Test: aci-base (main d3639d9006 + test-only forced failure) against aci-fix (the same + this commit), x86_64 running, x86_gcc2h queued.
- Open: test results on both, review (agent, then /code-review once), dupcheck again before ready. High-risk path: two approvals.
