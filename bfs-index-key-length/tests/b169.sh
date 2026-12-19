# b169.sh (VM 109, x86_gcc2): bfs from main 76688df9fd + bfs-index-key-length (bfs.kl). bfs.main and kernel.main come from b140 (same clone
# method, main 76688df9fd).
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
cd ~/b169 || exit 1; rm -rf src; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo APPLYFAILED; exit 1; }; git config core.autocrlf false
git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch APPLYFAILED"; exit 1; }
git checkout -q -b kl 76688df9fd || { echo "base APPLYFAILED"; exit 1; }
ls ~/b169/0001-*.patch > /dev/null || { echo "NO PATCHES, APPLYFAILED"; exit 1; }
git -c user.name=t -c user.email=t@t am -q ~/b169/0001-*.patch || { echo "am APPLYFAILED"; git am --abort; exit 1; }
git log --oneline -2 | cut -c1-80; [ -n "$(git diff --name-only 76688df9fd HEAD)" ] || { echo "NOTHING CHANGED, APPLYFAILED"; exit 1; }
mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b169/configure.log 2>&1; echo "configure rc $?")
(cd generated; for i in 1 2 3; do jam -q -j2 bfs > ~/b169/jam-b.log 2>&1 && exit 0; done; exit 1) || { grep -m8 error ~/b169/jam-b.log; echo "bfs BUILDFAILED"; exit 1; }
B=$(find generated/objects -path '*/kernel/file_systems/bfs/bfs' -type f | head -1); cp "$B" ~/b169/out/bfs.kl || { echo COPYFAILED; exit 1; }
echo "warnings in bfs: $(grep 'warning:' ~/b169/jam-b.log | grep -c file_systems/bfs)"
cd ~/b169/out; for b in bfs.main bfs.kl; do echo "$b: IsValidKeyLength $(nm $b | grep -c BPlusTree16IsValidKeyLength), _IsValidKeyLength $(nm $b | grep -c BPlusTree17_IsValidKeyLength)"; done
cmp -s bfs.main bfs.kl && echo "BFS IDENTICAL (fix not in binary?)"; md5sum * | cut -c1-8,33-; cd ~/b169; rm -rf src; sync; echo B169END
