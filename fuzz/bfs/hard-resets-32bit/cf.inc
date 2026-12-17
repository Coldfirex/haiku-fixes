cf() { checkfs -c $M > /tmp/cf.out 2>&1; r=$?; echo "checkfs rc $r"; tr "\r" "\n" < /tmp/cf.out | grep -av "^[[:space:]]*[0-9]* nodes processed" | grep -av "^ *$"; echo CFEND; }
# names that cannot be read, found without checkfs; not ls: it hides them on the first access after a mount
real() { find $M > /tmp/find.out 2> /tmp/find.err; echo "UNREADABLE $(wc -l < /tmp/find.err) of $(($(wc -l < /tmp/find.err) + $(wc -l < /tmp/find.out))) names"; sed "s/.*: //" /tmp/find.err | sort | uniq -c; head -3 /tmp/find.err; echo REALEND; }
