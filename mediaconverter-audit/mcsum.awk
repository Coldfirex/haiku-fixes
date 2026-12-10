# mcsum.awk res-*.txt: one line per case: build case | status | list left | outputs (name: size, frames) | alerts
function flush() {
	if (c != "") printf "%-8s %-12s | %-42s | left %-2s | %s%s\n", b, c, st, left, outs, al
	c = ""; st = ""; left = ""; outs = ""; al = ""
}
/^case / { flush(); split($2, a, "-"); b = a[1]; c = substr($2, length(b) + 2); sub(/:$/, "", c) }
/status after/ { s = $0; sub(/.*status after [0-9]+ s: '/, "", s); sub(/'; file line.*/, "", s); st = s }
/list items left/ { s = $0; sub(/.*list items left: /, "", s); sub(/;.*/, "", s); left = s }
/out: .*bytes/ { s = $0; sub(/.*out: /, "", s); sub(/ bytes.*/, "B", s); outs = outs s }
/out: .*open failed/ { s = $0; sub(/.*out: /, "", s); outs = outs s "; " }
/out:   track/ { s = $0; sub(/.*decoded /, "", s); sub(/ frames.*/, "", s); outs = outs " " s "fr; " }
/alert:/ { al = al " ALERT" }
/read-only add/ { flush(); s = $0; sub(/.*read-only add: /, "", s); printf "%-8s %-12s | %s\n", $1, "read-only", s }
/output folder:/ { s = $0; sub(/^ */, "", s); printf "%-8s %-12s |   %s\n", "", "", s }
END { flush() }
