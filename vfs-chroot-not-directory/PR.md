# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: vfs: chroot() to something that is not a directory fails with ENOTDIR

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 4 insertions(+).
Branch: Coldfirex/Source `vfs-chroot-not-directory`. Part of the stress-ng batch.

### vfs: chroot() to something that is not a directory fails with ENOTDIR

_user_change_root() made whatever the path resolved to the new root, also a regular file or a device node, and returned success. Every later path lookup in the process then started at that node. POSIX chroot() fails with [ENOTDIR] when "a component of path names an existing file that is neither a directory nor a symbolic link to a directory"; Linux (ksys_chroot() -> d_is_dir() check, -ENOTDIR) and FreeBSD (kern_chroot() -> change_dir(): "if (vp->v_type != VDIR) return (ENOTDIR)") check the type, as chdir() (set_cwd()) here does.

Found with stress-ng 0.21.04 chroot ("chroot(<file>), expected ENOTDIR, got instead errno=0").


## How this was tested

stress-ng `chroot`: chroot() to a regular file now fails with ENOTDIR (POSIX, Linux).

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
