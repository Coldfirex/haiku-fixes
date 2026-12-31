# bfs-attr-open-type: draft PR #2566 since 2026-12-30 (owner perf-scaling)

Branch bfs-attr-open-type, e032a29807, one commit. Attribute::Open() doesn't set cookie->type; WriteAttribute() stores it.
Reproduced on stock hrev60072+4859 with attrtype.c: x86_64 (G6VM 1) and x86_gcc2h (G6VM 12), type wrong 600 of 600 times each (small, large, and large that stays in its own file).
Duplicates checked 2026-12-30: no RenkuOS PR or issue; same code in Haiku, R5OS and air/OS. Merges cleanly with main and #2527.
Reviewed by the agent 2026-12-30: no code defect; PR text corrected, third test case added.
Next: runs with the fix on both VMs (running), /code-review, real hardware, then ready.
