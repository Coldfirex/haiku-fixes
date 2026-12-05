fs_shell: fix the atomic_get_and_set() wrapper macro

fssh_api_wrapper.h defines atomic_get_and_Set (capital S), a typo inherited
from Haiku (still present there). bfs_shell (the image build tool) stops
compiling as soon as BFS calls atomic_get_and_set(). Nothing calls it on main
yet; the BFS fsync series does, so this should land first.

Test (VM 108, x86_64, RenkuOS main 9cf526773, evidence-vm108-typo.txt):
build <build>bfs_shell with a test call to atomic_get_and_set() in BFS.
- main: error "'atomic_get_and_set' was not declared in this scope"
- with the fix: 0 errors, 0 warnings; also 0/0 without the test call.

History: v1 also carried the touch / fd 0 fix (Haiku 749198b508, #20525).
RenkuOS imported that itself in PR #763 (2e21baeca2, merged 2026-12-04), so
v2 (2026-12-04) dropped it and its UPSTREAM.md row. The old touch test and
laptop evidence stay here for reference (fs_shell_touch_test.sh,
evidence-laptop.txt).
