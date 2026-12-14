Title: bfs: put on the walker's stack only nodes it holds a reference to

FileSystemVisitor (used by checkfs and when resizing) keeps a reference to every node on its stack, and puts it when it pops the node. It pushed the root, the index directory, removed inodes and an inode's attribute directory after Vnode::Keep() without checking that get_vnode() had succeeded. When it had not (on a damaged or crafted volume, an attribute directory run that points to no valid inode), popping the node put a vnode the walker never got, and the VFS panicked: "put_vnode(...): not found!" during checkfs.

Now a node is pushed only when its reference was taken. An attribute directory that cannot be opened is reported and not visited.

Found by mounting fuzzed BFS images in the kernel. Haiku has the same code.

## Found by / Other systems

- **Found by:** fuzzing BFS images with `bfs_shell` built with AddressSanitizer and UBSan (bfsfuzz, campaigns c1-c15 in haiku-fixes fuzz/bfs); then confirmed with the running kernel's bfs on the same images (VM 108 x86_64, VM 109 x86_gcc2).
- **Other systems:** TODO per branch.
- Haiku has the same code as RenkuOS.

## Revert plan

Revert the commit. Nothing depends on it; a volume damaged this way then again reaches the code path it guards.

## How this was tested

TODO (shared section: fuzz regressions, kernel rounds 2-5, soak, crash tests, boot loader).

Assisted-by: Claude Opus 5.5
