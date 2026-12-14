# hangbt.sh <bfs_shell> <img...>: backtrace of a hung bfs_shell run
B=$1; shift
cd ~/bfsfuzz
python3 -c '
import importlib.util
spec = importlib.util.spec_from_file_location("bf", "/home/ashearer/bfsfuzz/bfsfuzz.py")
bf = importlib.util.module_from_spec(spec); spec.loader.exec_module(bf)
print(bf.SCRIPT, end="")' > /tmp/hang-script.txt
for img in "$@"; do
	cp $img /tmp/hang.img
	echo "== $img"
	ASAN_OPTIONS=detect_leaks=0 timeout -s INT 25 gdb -q -batch \
		-ex "run /tmp/hang.img < /tmp/hang-script.txt > /tmp/hang-out.txt 2>&1" \
		-ex "thread apply all bt 16" $B 2>&1 \
		| grep "^#\|^Thread\|exited\|signal" | cut -c1-150 | head -30
	grep -v "^[-dl]r" /tmp/hang-out.txt | tail -n 4 | cut -c1-120
done
