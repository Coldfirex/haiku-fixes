# Unwrap hard-wrapped paragraphs in a PR.md body (after the "Branch:" line); indented blocks become fenced code.
function flush() { if (para != "") { print para; para = "" } }
function endcode() { if (incode) { print "```"; incode = 0 } }
!body { print; if ($0 ~ /^Branch: /) body = 1; next }
/^[ \t]/ { flush(); if (!incode) { print "```"; incode = 1 } sub(/^  /, ""); print; next }
{ endcode() }
/^$/ { flush(); print; next }
/^#|^\||^Assisted-by: |^```/ { flush(); print; next }
{ para = (para == "" ? $0 : para " " $0) }
END { flush(); endcode() }
