# replay.sh <bfs_shell> <campaign dirs...>: replay every saved image and count
# "original kind|result" pairs
B=$1; shift
for d in "$@"; do
	for img in ~/bfsfuzz/$d/*.img; do
		k=$(head -n 1 ${img%.img}.log | cut -c1-70)
		r=$(timeout 60 python3 ~/bfsfuzz/bfsfuzz.py -r $B $img 2>&1 \
			| grep "^replay:" | sed 's/^replay: //' | cut -c1-90)
		echo "$k|$r"
	done
done | sort | uniq -c | sort -rn
