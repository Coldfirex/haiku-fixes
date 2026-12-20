# kdlrun.sh <vmid> <serial file on host> <outfile> <command>...: types each command into KDL via sendkey and
# saves the new serial output. A leading "  " command absorbs a lost first key; keep a trailing space on commands
# (the key before Enter is sometimes lost).
ROOT="ssh -i $HOME/.ssh/proxmox_root_ed25519 -o IdentitiesOnly=yes -o LogLevel=ERROR root@<proxmox host>"
id=$1 ser=$2 out=$3; shift 3; S1=$($ROOT "wc -c < $ser")
{ for c in "$@"; do if [ "$c" = "<enter-kdl>" ]; then echo "sendkey alt-sysrq-d"; sleep 3; continue; fi
  printf '%s' "$c" | fold -w1 | while IFS= read -r ch; do case "$ch" in " "|"") echo "sendkey spc";; -) echo "sendkey minus";; .) echo "sendkey dot";; _) echo "sendkey shift-minus";; *) echo "sendkey $ch";; esac; sleep 0.25; done
  echo "sendkey ret"; sleep 4; done; sleep 2; } | $ROOT "qm monitor $id" > /dev/null 2>&1
sleep 2; $ROOT "tail -c +$((S1+1)) $ser | tr -d '\r'" > "$out"; wc -l < "$out"
