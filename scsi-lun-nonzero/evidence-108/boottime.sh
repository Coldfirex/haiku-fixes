# boottime.sh <S> <P...>: start VM 108, print seconds until ssh answers
S=$1; shift; t0=$(date +%s); "$@" 'qm start 108' ; for i in $(seq 1 120); do timeout 6 sh $S/vm.sh <vm-ip> true 2>/dev/null && break; sleep 2; done; echo "boot to ssh: $(( $(date +%s) - t0 )) s"
