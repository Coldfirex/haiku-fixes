#!/bin/sh
# soak.sh <variant> <minutes> : maplock2 for half the time, then life + killmap rounds; usage before/after.
V=$1; M=${2:-30}; R=~/nvmm/results/$V; mkdir -p $R; cd ~/nvmm
{
	date; ./nvstress usage
	./nvstress maplock2 $((M * 30)) | tail -2
	end=$(( $(date +%s) + M * 30 ))
	n=0
	while [ $(date +%s) -lt $end ]; do
		./nvstress life 30 4 | head -1; ./nvstress killmap 20 | head -1; n=$((n + 1))
	done
	sleep 2; echo "$n life+killmap rounds"; ./nvstress usage; date
} > $R/soak.txt 2>&1
echo done >> $R/soak.txt
