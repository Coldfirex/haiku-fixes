# kdl109.sh: helpers to drive the kernel debugger of VM 109 (booked by nvmm-audit) and read its output from a memory dump on the host
S0=/c/Users/Alan/AppData/Local/Temp/claude/ca7dd5780012f1f0/6fd6e46e-2c50-4c23-87e4-b7a3508b9f30/scratchpad
HOST() { ssh -i ~/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o ConnectTimeout=10 -o LogLevel=ERROR root@192.168.250.240 "$1"; }
mon() { HOST "echo '$1' | qm monitor 109" | grep -v "^qm>\|Entering\|^$"; }
key() { sh $S0/pve/pve.sh PUT /nodes/pve/qemu/109/sendkey -d key=$1 > /dev/null 2>&1; }
line() { s="$1"; i=0; while [ $i -lt ${#s} ]; do c="${s:$i:1}"; case "$c" in " ") key spc;; "_") key shift-minus;; *) key "$c";; esac; i=$((i+1)); done; key ret; sleep 1; }
# kread <offset> <length>: print guest physical memory (the syslog ring buffer)
kread() { HOST "echo 'pmemsave $1 $2 \"/var/tmp/nvmm109.mem\"' | qm monitor 109 > /dev/null 2>&1; tr -d '\000' < /var/tmp/nvmm109.mem"; }
