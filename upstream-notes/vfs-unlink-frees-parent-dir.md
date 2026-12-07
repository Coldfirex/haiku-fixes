DRAFT for Coldfirex to post (ticket or review comment on bc46fb3e). Not posted.

Subject: common_unlink() frees the parent directory's vnode on every unlink

Since bc46fb3e ("kernel/fs: Institute a vnode undertaker"), common_unlink()
in src/system/kernel/fs/vfs.cpp ends with:

	// If nobody else is using this vnode, we don't want this removal
	// to go through the vnode undertaker, so release it directly.
	dec_vnode_ref_count(vnode.Detach(), true, false);

The vnode here is the one fd_and_path_to_dir_vnode() returned. That is the
*directory* the entry is removed from, not the removed node. The removed
node's vnode is handled by the file system itself (BFS: Inode::Remove() gets
it through a Vnode object, calls remove_vnode(), and puts it again). The commit message says "We still (try to)
free vnodes directly in unlink(), though, so that removal writes go through",
so I think the intent was the removed node, and the parent directory is freed
by accident.

Effect: unless something else holds a reference to the directory, every
unlink() frees the directory's vnode (free_vnode() -> the FS's fsync() and
put_vnode()), and the next unlink() in the same directory reads it back in
(get_vnode -> read_vnode). Deleting N files from one directory therefore
frees and reloads that directory N times.

On a BFS branch where fsync() really writes the journal (a durability fix I'm
preparing separately), this made deleting many files from one directory
about 30x slower, because each free_vnode() triggered a log flush. I worked
around it in BFS (fsync is a no-op for nodes without open descriptors), but
the extra free/reload per unlink also exists without that change.

Question: should common_unlink() release the directory normally, i.e.
put_vnode() / dec_vnode_ref_count(..., false, false), and only release the
removed node directly? If freeing the directory is intended (to push the
directory's own changes out?), a comment saying so would help.

I have not measured the cost on stock BFS separately. I can do that if it
helps.
