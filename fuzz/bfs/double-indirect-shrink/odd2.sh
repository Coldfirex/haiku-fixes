# odd2.sh <bfs_shell> <bs>: as odd.sh, and show the messages around the big copy, free space and file size
cd ~/bfsfuzz; sh odd.sh $1 $2; D=/tmp/odd
echo "-- last messages of the write:"; tail -c 1500 $D/out | sed 's/fssh:\/> //g' | grep -a -v '^ *$' | tail -n 6 | cut -c1-200
printf "statfs /myfs\nls /myfs/big\nls /myfs\nquit\n" | timeout 100 $1 $D/o.img > $D/ls 2>&1; grep -a -i "free\|block\|total" $D/ls | head -8 | cut -c1-160; grep -a " big" $D/ls | head -1; echo "small files: $(grep -a -c ' s[0-9]' $D/ls)"
