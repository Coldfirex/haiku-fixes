# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: vfs: fix the cleanup when publish_vnode() fails to create sub vnodes

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 11 insertions(+), 10 deletions(-).
Branch: Coldfirex/Source `kernel-vfs-publish-vnode-cleanup`. Part of the stress-ng batch.

### vfs: fix the cleanup when publish_vnode() fails to create sub vnodes

If creating a sub vnode or the special (FIFO) sub node failed, publish_vnode() walked up from subVolume, the last layer it had tried, with "while (subVolume->super_volume != volume)". On a volume without layers, subVolume is the volume itself and its super_volume is NULL, so the loop dereferenced NULL. That is the case for pipe(): the pipe's node lives on rootfs, and create_fifo_vnode() fails when memory is short:

```
PANIC: vm_page_fault: unhandled page fault in kernel space at 0x18
publish_vnode() <- rootfs_create_special_node() <- _user_create_pipe()
```

(0x18 is fs_volume::ops.) With layers, the loop also never deleted the deepest layer's sub vnode when only the special sub node failed.

Remember the deepest layer whose sub vnode was created, and delete the sub vnodes from there up to, but not including, the volume.

Seen with stress-ng --resources 8 --fork 8 --vm 2 --vm-bytes 90%.


## How this was tested

stress-ng `resources` panic in pipe() under memory exhaustion: 0/28 with this change.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
