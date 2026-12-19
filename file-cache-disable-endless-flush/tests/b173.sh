# b173.sh (VM 109, x86_gcc2): kernel_x86 from main 76688df9fd + vm-write-error-alone (kernel.we). kernel.main (3e87b746) and bfs.main
# (03eb478a) come from b140 (same clone method, main 76688df9fd).
export LIBRARY_PATH="%A/lib:/boot/system/lib"; . /boot/system/boot/SetupEnvironment 2>/dev/null
cd ~/b173 || exit 1; rm -rf src; git clone -q --no-checkout ~/perf32/tree src && cd src || { echo APPLYFAILED; exit 1; }; git config core.autocrlf false
git fetch -q https://github.com/RenkuOS/Source.git main || { echo "fetch APPLYFAILED"; exit 1; }
git checkout -q -b we 76688df9fd || { echo "base APPLYFAILED"; exit 1; }
ls ~/b173/0001-*.patch > /dev/null || { echo "NO PATCHES, APPLYFAILED"; exit 1; }
git -c user.name=t -c user.email=t@t am -q ~/b173/0001-*.patch || { echo "am APPLYFAILED"; git am --abort; exit 1; }
git log --oneline -2 | cut -c1-80; [ -n "$(git diff --name-only 76688df9fd HEAD)" ] || { echo "NOTHING CHANGED, APPLYFAILED"; exit 1; }
echo "B_PARTIAL_WRITE lines: $(grep -c B_PARTIAL_WRITE src/system/kernel/vm/vm_page_writer.cpp)"
mkdir generated && cp -r ~/perf32/tree/generated/download ~/perf32/tree/generated/build_packages generated/ && (cd generated && ../configure > ~/b173/configure.log 2>&1; echo "configure rc $?")
(cd generated; for i in 1 2 3; do jam -q -j2 kernel_x86 > ~/b173/jam-k.log 2>&1 && exit 0; done; exit 1) || { grep -m8 error ~/b173/jam-k.log; echo "kernel BUILDFAILED"; exit 1; }
K=$(find generated/objects -path '*/system/kernel/kernel_x86' -type f | head -1); cp "$K" ~/b173/out/kernel.we || { echo COPYFAILED; exit 1; }
echo "warnings in vm/: $(grep 'warning:' ~/b173/jam-k.log | grep -c 'kernel/vm/')"
cd ~/b173/out; for k in kernel.main kernel.we; do echo "$k: vm_page_write_modified_page_range size $(nm -S $k | grep ' vm_page_write_modified_page_range$' | awk '{print $2}')"; done
cmp -s kernel.main kernel.we && echo "KERNEL IDENTICAL (fix not in binary?)"; md5sum * | cut -c1-8,33-; cd ~/b173; rm -rf src; sync; echo B173END
