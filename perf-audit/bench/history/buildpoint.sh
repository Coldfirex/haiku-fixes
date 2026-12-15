#!/bin/bash
# buildpoint.sh <build number> <main commit> [package revision, default 1]: on the laptop, build haiku + haiku_devel
# packages at that commit with GCC 15 (UserBuildConfig in ~/perf/tree), into ~/bench/pkg/haiku-N.hpkg, haiku_devel-N.hpkg.
N=$1; C=$2; R=${3:-1}
export SSH_ASKPASS=/c/Users/Alan/AppData/Local/Temp/claude/s/113777346972/scratchpad/askpass.sh SSH_ASKPASS_REQUIRE=force DISPLAY=:0
timeout 10000 ssh -o LogLevel=ERROR -o ServerAliveInterval=30 user@192.168.250.130 "export LIBRARY_PATH=/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib WGETRC=~/bench/wgetrc
cd ~/perf/tree && rm -f generated/build/haiku-revision && git checkout -q -f $C && echo \"[$N] at \$(git log -1 --format='%h %cd' --date=short)\" && cd generated || exit 1
S=\$(date +%s); HAIKU_REVISION=hrev60072_$N nice jam -q -j8 haiku.hpkg haiku_devel.hpkg > ~/bench/jam-$N.log 2>&1; echo \"[$N] jam \$? in \$(( \$(date +%s)-S )) s\"
grep -m4 -E '^\.\.\.failed|error:' ~/bench/jam-$N.log; grep -q "^\.\.\.failed" ~/bench/jam-$N.log && { echo "[$N] BUILD FAILED, no package"; exit 1; }
for p in haiku haiku_devel; do
	rm -rf ~/bench/rp && mkdir ~/bench/rp && package extract -C ~/bench/rp objects/haiku/x86_64/packaging/packages/\$p.hpkg || exit 1
	[ $R != 1 ] && sed -i 's/hrev60072_${N}-1/hrev60072_${N}-$R/g' ~/bench/rp/.PackageInfo
	rm -f ~/bench/pkg/\$p-$N.hpkg && package create -C ~/bench/rp ~/bench/pkg/\$p-$N.hpkg > /dev/null && echo \"[$N] \$p: \$(package list -i ~/bench/pkg/\$p-$N.hpkg | awk '/version:/ {print \$2}')\"
done; rm -rf ~/bench/rp"
