# bfs-attr-open-type: PR #2566, ready 2026-12-30 (owner perf-scaling)

**State: merged as RenkuOS PR #2566 (merge 1389a427) on 2026-12-31 UTC.**

Branch bfs-attr-open-type, e032a29807, one commit. Attribute::Open() doesn't set cookie->type; WriteAttribute() stores it.
Reproduced on stock hrev60072+4859 with attrtype.c: x86_64 (G6VM 1) and x86_gcc2h (G6VM 12), type wrong 600 of 600 times each (small, large, and large that stays in its own file).
Duplicates checked 2026-12-30: no RenkuOS PR or issue; same code in Haiku, R5OS and air/OS. Merges cleanly with main and #2527.
Reviewed by the agent 2026-12-30: no code defect; PR text corrected, third test case added.
With the fix 2026-12-30: type right 600 of 600 times on x86_64 and x86_gcc2h, 60 s attribute load without errors, checkfs -c clean (evidence/). `/code-review` found nothing. CI green.
The first VM runs panicked in another test program (writes in pieces); that is the panic #2458 fixes, stock has it too, and the test base is older than that merge.
Laptop (NVMe) 2026-12-30: stock wrong 600 of 600, with the fix right 600 of 600, 5 minutes of load (10,388 rounds) without errors, checkfs exit 0; its "could be freed" number is the same on stock.
Dupcheck clean. Next: approvals (file system: 2).
