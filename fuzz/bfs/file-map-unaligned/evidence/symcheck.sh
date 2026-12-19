# symcheck.sh <bfs add-on> [kernel]: every undefined symbol must be exported by the kernel (default: running one) or be weak
k=${2:-/boot/system/kernel_x86_64}; nm -D --defined-only $k | awk '{print $NF}' | sed 's/@.*//' | sort -u > /tmp/ksyms
nm -D --undefined-only "$1" | awk '$1!="w" && $1!="v" {print $NF}' | sed 's/@.*//' | sort -u > /tmp/bsyms; m=$(comm -23 /tmp/bsyms /tmp/ksyms)
echo "undefined $(wc -l < /tmp/bsyms), missing $(echo -n "$m" | grep -c .)"; [ -n "$m" ] && echo "$m" | head; [ -z "$m" ] && echo SYMOK
