# Disk device manager: deleting a partition unmounts a volume that is in use (CLAIMED 2026-12-30, owner kernel-slab-disk (alan-be), branch ddm-delete-mounted-partition)

**State: merged as RenkuOS PR #2567 (merge 939b555f) on 2026-12-31 UTC.**
REPRODUCED 2026-12-30 on stock 4859 (x86_64, disk image, t575): deleting a primary partition, a logical partition, or an extended partition with a mounted
logical one works while a program writes to the volume. The volume is unmounted by force, the writes fail with "Bad file descriptor", the partition is gone.
_user_delete_child_partition() never checks for mounted volumes. DriveSetup only looks at the selected partition, so it allows this for an extended partition.
No RenkuOS PR or issue found, Haiku has the same code. Draft #2351 changes the same file elsewhere.
PR #2567 (225c7bdb13), tests done (t576 on G6VM 3 and 11, t577 on the laptop). Forks: R5OS has the same check with the same error code since 2026-12-26 (55569f232c, found only after coding, credited in the PR); air/OS and Haiku do not.
Results: main deletes mounted partitions, the fixed kernel answers B_BUSY; mount/delete race never both on the fixed kernel (200 rounds on each VM, 1000 on the laptop; main 137 and 128 of 200 on the VMs), 0 panics. Laptop: no run without the fix (test script mistake); 26 "still referenced" unmount messages in the first 6 s of the race, cause not known. Not tested: GPT.
Reviews of 225c7bdb13: renkuos-code-reviewer (opus) no blockers, /code-review high no findings in the change, dupcheck only own draft #2351 (other functions). Own commit kept with credit to R5OS (user, 2026-12-30), ready for review since then.

