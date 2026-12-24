# bv332.sh (VBox, x86_64, ~/b133/src in place): #1959 v4 + checkfs message (0e4fc03f75, message on stdout) on f3caf70166
# -> <disk_system>bfs = ds.msg2. Tree back after.
export LIBRARY_PATH=/boot/system/lib:/boot/system/develop/lib; cd ~/b133/src || exit 1; R=$(git symbolic-ref -q --short HEAD || git rev-parse HEAD)
[ -z "$(git status --short --untracked-files=no)" ] || { echo "TREE NOT CLEAN, stop"; exit 1; }
O=~/b332/out; mkdir -p $O; F() { find generated/objects -path "*$1" -type f | head -1; }
dl() { find generated/objects -path "*disk_systems/bfs*" -name "*.o" -delete; rm -f "$(F disk_systems/bfs/bfs)"; }
back() { git am --abort 2>/dev/null; git checkout -q -f $R; dl; }
git checkout -q -f --detach f3caf70166 || { echo "checkout FAILED"; back; exit 1; }
git -c user.name=t -c user.email=t@t am -q ~/b332/0001-*.patch ~/b332/0002c.patch || { echo "am FAILED"; back; exit 1; }
echo "tree $(git rev-parse HEAD^{tree} | cut -c1-10) commits $(git log --oneline f3caf70166..HEAD | wc -l)"
dl; (cd generated; for i in 1 2; do jam -q -j2 '<disk_system>bfs' > ~/b332/jam.log 2>&1 && exit 0; done; exit 1) || { echo BUILDFAILED; grep -m10 "error\|ERROR" ~/b332/jam.log; back; exit 1; }
cp "$(F disk_systems/bfs/bfs)" $O/ds.msg2; echo "warnings BFSAddOn: $(grep -c 'BFSAddOn.cpp.*warning' ~/b332/jam.log)"
echo "strings: $(strings $O/ds.msg2 | grep -c 'repaired completely')"
back; echo "tree back at $(git rev-parse --short=10 HEAD), status lines $(git status --short --untracked-files=no | wc -l)"
md5sum $O/ds.msg2 | cut -c1-8; echo BV332END
