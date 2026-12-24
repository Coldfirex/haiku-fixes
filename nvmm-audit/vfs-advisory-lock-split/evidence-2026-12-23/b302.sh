# b302.sh (VM 108, x86_64, ~/k1448/src in place): the two lock fixes on main fe316a2968 -> kernel_x86_64.lk (TEST
# ONLY, same base as the tested kernel 69f9a268). Tree restored after.
export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/k1448/src || exit 1; R=$(git symbolic-ref -q --short HEAD || git rev-parse HEAD)
[ -z "$(git status --short --untracked-files=no)" ] || { echo "TREE NOT CLEAN, stop"; exit 1; }
O=~/b302/out; mkdir -p $O; F() { find generated/objects -path "*$1" -type f | head -1; }
back() { git am --abort 2>/dev/null; git checkout -q -f $R; rm -f "$(F system/kernel/fs/vfs.o)"; }
git checkout -q -f --detach fe316a2968 || { echo "checkout FAILED"; back; exit 1; }
git -c user.name=t -c user.email=t@t am -q ~/b302/0001-*.patch ~/b302/0002-*.patch || { echo "am FAILED"; back; exit 1; }
echo "applied: $(git log --oneline -2 | tr '\n' ' ')"; grep -c 'take it before the cut\|const bool shared = flock->l_type == F_RDLCK' src/system/kernel/fs/vfs.cpp
rm -f "$(F system/kernel/fs/vfs.o)" "$(F system/kernel/kernel_x86_64)"; echo "$(date +%T) building kernel"
(cd generated; jam -q -j2 kernel_x86_64 > ~/b302/jam.log 2>&1) || { echo BUILDFAILED; grep -m10 'error' ~/b302/jam.log; back; exit 1; }
K=$(F system/kernel/kernel_x86_64); echo "$(date +%T) built $K"; cp $K $O/kernel_x86_64.lk; nm -S $O/kernel_x86_64.lk | grep -c 'test_advisory_lock\|release_advisory_lock'
back; echo "tree back at $(git rev-parse --short=10 HEAD), status lines $(git status --short --untracked-files=no | wc -l)"; md5sum $O/kernel_x86_64.lk | cut -c1-8; echo B302END
