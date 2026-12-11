#!/bin/sh
# run.sh <variant> <suite...> : NVMM tests on the laptop, logs in ~/nvmm/results/<variant>/
# suites: assist preempt sig kill close life killmap maplock maplock2 hvasize
V=$1; shift
R=~/nvmm/results/$V; mkdir -p $R; cd ~/nvmm
{ date; uname -v; md5sum /boot/system/add-ons/kernel/drivers/bin/nvmm \
	/boot/system/non-packaged/add-ons/kernel/drivers/bin/nvmm 2>/dev/null; \
	listimage 1 | grep -i nvmm; } > $R/base.txt 2>&1
for s in "$@"; do
	echo "== $s $(date +%T)"
	case $s in
	assist) { ./io_assist; echo "exit=$?"; ./mem_assist; echo "exit=$?"; } > $R/assist.txt 2>&1
		grep -E "exit=|All tests" $R/assist.txt; grep -c "Test .* passed" $R/assist.txt;;
	preempt) ./preempt_race 60 > $R/preempt.txt 2>&1; tail -1 $R/preempt.txt;;
	life) { ./nvstress usage; ./nvstress life 30 4; sleep 2; ./nvstress usage; } > $R/life.txt 2>&1; cat $R/life.txt;;
	maplock2) ./nvstress maplock2 ${MAPSECS:-120} > $R/maplock2.txt 2>&1; tail -2 $R/maplock2.txt;;
	*) ./nvstress $s > $R/$s.txt 2>&1; tail -2 $R/$s.txt;;
	esac
done
