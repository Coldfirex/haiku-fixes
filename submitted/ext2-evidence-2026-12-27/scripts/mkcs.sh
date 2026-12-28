D=$(mktemp -d /tmp/e2c.XXXXXX); cd $D || exit 1; exec 3>&1 1>&2
mk() { truncate -s 32M $1.img; mke2fs -q -F -t ext4 -b $4 -J size=4 -O $2 $1.img || exit 1
 head -c 40960 /dev/zero | tr '\0' x > a; printf 'write a f\n' | debugfs -w $1.img >/dev/null 2>&1
 bl=$(debugfs -R "blocks /f" $1.img 2>/dev/null | tr -s ' ' ',' | sed 's/,$//;s/^,//')
 [ -z "$3" ] || printf "jo $3\njw -b $bl a\njc\n" | debugfs -w $1.img 2>&1 | grep -v '^debugfs'
 e2fsck -fy $1.img >/dev/null 2>&1; e2fsck -fn $1.img >/dev/null 2>&1; echo "$1 rc $?, journal super block at $(( $(debugfs -R 'bmap <8> 0' $1.img 2>/dev/null | tail -1) * $4 ))"; dumpe2fs -h $1.img 2>/dev/null | grep -i '^journal'; }
mk c4 '64bit,metadata_csum' '-c -v 3' 4096; mk c4s '^64bit,metadata_csum' '-c -v 3' 4096; mk c1 '64bit,metadata_csum' '-c -v 3' 1024; mk n4 '64bit,metadata_csum' '' 4096
cp c4.img w4.img; p=$(( $(debugfs -R 'bmap <8> 0' c4.img 2>/dev/null | tail -1) * 4096 )); printf '\1\2\3\4' | dd of=w4.img bs=1 seek=$((p+252)) conv=notrunc 2>/dev/null; e2fsck -fn w4.img; echo "w4 rc $? (wrong checksum on purpose)"
tar czf - *.img >&3; echo "folder $D"
