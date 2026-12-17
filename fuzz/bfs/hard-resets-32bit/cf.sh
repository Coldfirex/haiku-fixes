# cf.sh <mount point> <label>: checkfs, and everything it complains about
checkfs -c $1 > /tmp/cf.out 2>&1; r=$?; tr '\r' '\n' < /tmp/cf.out > /tmp/cf.txt; echo "$2: rc $r, $(grep -a "nodes checked\|not alloc\|already set$\|could be f" /tmp/cf.txt | tr -d '\t' | tr -s ' ' | tr '\n' ' ') COMPLAINTS $(grep -a -c "(inode = " /tmp/cf.txt)"; grep -a "(inode = " /tmp/cf.txt | cut -c1-120 | head -4
