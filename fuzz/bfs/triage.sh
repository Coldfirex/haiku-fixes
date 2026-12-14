# one entry per kind: the first saved log's kind line and top frames
cd ~/bfsfuzz/${1:-c2}
for f in $(ls -tr *.log); do
	k=$(head -n 1 $f)
	grep -qxF "$k" /tmp/seen.$$ 2>/dev/null && continue
	echo "$k" >> /tmp/seen.$$
	echo "=== $k   ($f)"
	grep -m1 "runtime error\|ERROR: AddressSanitizer" $f | sed 's/^.*\.\.\/src\///' | cut -c1-150
	grep "^    #[0-9] " $f | grep -v "fssh_panic\|__asan\|__ubsan\|libsanitizer\|kernel_debugger" | head -n 5 | sed 's/^    #/#/; s/ 0x[0-9a-f]* in / /; s/\.\.\/src\/add-ons\/kernel\/file_systems\/bfs\///; s/\.\.\/src\///' | cut -c1-140
done
rm -f /tmp/seen.$$
