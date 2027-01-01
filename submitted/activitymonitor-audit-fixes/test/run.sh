# usage: run.sh <source dir>   builds and runs both programs against that source
T=$(cd "$(dirname "$0")" && pwd); cd "$T/$1" || exit 9
H=/boot/system/develop/headers/private; export LD_LIBRARY_PATH=
I="-I. -I$T -I$H/interface -I$H/shared -I$H/system -I$H/kernel -I$H"
case $(gcc -dumpversion) in 2.*) A="-Dprivate=public -Dprotected=public"; L="";; *) A="-fno-access-control"; L="";; esac
LIBS="-lbe -ltracker -lmedia -lbnetapi -lnetwork -lshared -llocalestub"
O=$T/out-$1; rm -rf $O; mkdir $O
# the access switch must not reach the system C++ headers
PRE="-include $T/pre.h"
g++ -O2 -w $I $PRE $A -Dmain=am_main -c ActivityMonitor.cpp -o $O/am.o || exit 1
for f in DataSource SettingsWindow SystemInfoHandler ActivityWindow; do g++ -O2 -w $I $PRE $A -c $f.cpp -o $O/$f.o || exit 1; done
g++ -O2 -w $I $PRE $A -include $T/fakeinfo.h -c SystemInfo.cpp -o $O/SystemInfo.o || exit 1
g++ -O2 -w $I $PRE $A -include $T/failsave.h -c ActivityWindow.cpp -o $O/ActivityWindowFail.o || exit 1
g++ -O2 -w $I $PRE $A -c $T/test.cpp -o $O/test.o || exit 1
g++ -O2 -w $I $PRE $A -c $T/test2.cpp -o $O/test2.o || exit 1
g++ -O2 -w $I $PRE $A -DFAILSAVE -c $T/test2.cpp -o $O/test2f.o || exit 1
C="$O/am.o $O/DataSource.o $O/SettingsWindow.o $O/SystemInfoHandler.o $O/SystemInfo.o"
g++ -o $O/test $O/test.o $C $O/ActivityWindow.o $LIBS || exit 1
g++ -o $O/test2 $O/test2.o $C $O/ActivityWindow.o $LIBS || exit 1
g++ -o $O/test2f $O/test2f.o $C $O/ActivityWindowFail.o $LIBS || exit 1
g++ -O2 -w $I $PRE $A -c $T/rate.cpp -o $O/rate.o && g++ -o $O/rate $O/rate.o $O/DataSource.o $O/SystemInfo.o $O/SystemInfoHandler.o $LIBS || exit 1
echo BUILD-OK $1
SET="$HOME/config/settings/ActivityMonitor settings"; rm -f $T/set.bak; [ -f "$SET" ] && cp -a "$SET" $T/set.bak
for p in rate test test2 test2f; do echo "=== $1 $p"; $O/$p > $O/$p.log 2>&1 & P=$!; n=0
 while kill -0 $P 2>/dev/null && [ $n -lt 60 ]; do sleep 1; n=$((n+1)); done; kill -0 $P 2>/dev/null && { echo TIMEOUT; kill -9 $P; }; cat $O/$p.log; done
if [ -f $T/set.bak ]; then cp -a $T/set.bak "$SET"; else rm -f "$SET"; fi
