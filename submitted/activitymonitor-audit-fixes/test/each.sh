T=$(cd "$(dirname "$0")" && pwd); H=/boot/system/develop/headers/private
D="-Wno-deprecated-declarations"; case $(gcc -dumpversion) in 2.*) D="";; esac
for b in leaks rates windows graph settings new old; do cd $T/$b || exit 9; n=0; : > $T/w-$b.log
 for f in ActivityMonitor ActivityView ActivityWindow DataSource SettingsWindow SystemInfo SystemInfoHandler; do
 g++ -O2 -Wall -Wno-multichar $D -I. -I$H/interface -I$H/shared -I$H/system -I$H/kernel -I$H -c $f.cpp -o $T/x-$b-$f.o 2>>$T/w-$b.log || n=1; done
 g++ -o $T/app-$b $T/x-$b-*.o -lbe -ltracker -lmedia -lbnetapi -lnetwork -lshared -llocalestub 2>>$T/w-$b.log || n=1
 echo "$b failed=$n warnings=$(grep -c 'warning:' $T/w-$b.log)"; done
