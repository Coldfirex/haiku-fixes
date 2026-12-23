# st.sh: general stress of the descriptor code
for s in dup poll select close fcntl sockfd sockpair pipe fork epoll open lockf; do stress-ng --$s 4 -t 30 --temp-path /boot/home/b105 2>&1 | grep -a "successful\|fail\|unsucc\|skipped\|invalid\|nrecogn" | tail -n 2 | cut -c1-150 | sed "s/^/$s: /"; done; echo FDEND
