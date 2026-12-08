# vfs: chroot() to something that is not a directory fails with ENOTDIR

_user_change_root() made whatever the path resolved to the new root,
also a regular file or a device node, and returned success. Every
later path lookup in the process then started at that node. POSIX
chroot() fails with [ENOTDIR] when "a component of path names an
existing file that is neither a directory nor a symbolic link to a
directory"; Linux (ksys_chroot() -> d_is_dir() check, -ENOTDIR) and
FreeBSD (kern_chroot() -> change_dir(): "if (vp->v_type != VDIR)
return (ENOTDIR)") check the type, as chdir() (set_cwd()) here does.

Found with stress-ng 0.21.04 chroot ("chroot(<file>), expected ENOTDIR,
got instead errno=0").


