#!/bin/bash
# mklinks.sh <folder>...: write PR-LINK.txt (compare URL with title= and body= from PR.md) in each folder
enc() { perl -pe 's/([^A-Za-z0-9\-._~])/sprintf("%%%02X", ord($1))/ge'; }
for d in "$@"; do
	b=$(basename "$d")
	title=$(sed -n 's/^Title: //p' "$d/PR.md" | head -1)
	body=$(awk 'go { print } /^Branch: /{ go = 1 }' "$d/PR.md" | sed '1{/^$/d}')
	if grep -q "PENDING" "$d/PR.md"; then echo "$b: PR.md still has PENDING, skipped"; continue; fi
	printf 'https://github.com/RenkuOS/Source/compare/main...Coldfirex:Source:%s?expand=1&title=%s&body=%s\n' \
		"$b" "$(printf '%s' "$title" | enc)" "$(printf '%s' "$body" | enc)" > "$d/PR-LINK.txt"
	echo "$b: $(wc -c < "$d/PR-LINK.txt") bytes"
done
