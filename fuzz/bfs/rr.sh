# rr.sh <bfs_shell>: clear bitmap bits of reserved blocks (5, and 3-7 and 9),
# mount (repair), then checkfs
B=$1; T=/tmp/rr; mkdir -p $T; export ASAN_OPTIONS=detect_leaks=0
for pat in "5" "3 4 5 6 7 9"; do
	cp ~/bfsfuzz/seeds/seed1k.img $T/v.img
	python3 - $T/v.img $pat <<'PY'
import sys
f = open(sys.argv[1], 'r+b'); bs = 1024
for b in map(int, sys.argv[2:]):
	f.seek(bs + b // 8); c = f.read(1)[0]
	f.seek(bs + b // 8); f.write(bytes([c & ~(1 << (b % 8))]))
PY
	out=$(printf "sync\nquit\n" | $B $T/v.img 2>&1 | grep -o "Space for .*reserved!\|volume reports.*\|Could not.*\|AddressSan.*\|runtime error.*" | tr '\n' ';')
	chk=$(printf "checkfs -c /myfs\nquit\n" | $B $T/v.img 2>&1 | grep -o "volume reports.*\|blocks.*wrong.*\|[0-9]* blocks could be freed.*\|AddressSan.*" | tr '\n' ';')
	echo "clear [$pat] $B: mount: $out checkfs: ${chk:-clean}"
done
