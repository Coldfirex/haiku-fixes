# speed.pl <dir>: BFS speed with normal free space; every part ends with sync, times in seconds.
use strict; use Time::HiRes qw(time); my($d)=@ARGV; $|=1; my $t;
sub st { $t=time } sub en { system('sync'); printf "%-8s %.2f\n",$_[0],time-$t }
mkdir "$d/s"; st(); for my $i (0..19999){ open my $h,'>:raw',"$d/s/f$i" or die "create: $!"; print $h 'x' x 1024; close $h } en('create');
st(); unlink "$d/s/f$_" for 0..19999; en('delete');
my $M='y' x 1048576; st(); open my $h,'>:raw',"$d/big" or die; print $h $M for 1..1024; close $h; en('write1g'); st(); unlink "$d/big"; en('rm1g');
st(); system("cp -a /boot/system/develop/headers $d/h1"); en('copy'); st(); system("rm -rf $d/h1"); en('rmtree');
# the fulld.pl step mix (1 MiB data, truncate, 200 KiB attribute, 400 char symlink over 30 slots), 120 s, plenty of space
open my $a,'>:raw','/tmp/sp.attr'; print $a 'A' x 204800; close $a; my $s=0; my $e=time+120; my $bad=0;
while(time<$e){ my $k=$s%30; my $f="$d/v$k"; unlink $f; my $op=$s%4; my $ok;
 if($op==0){ open my $o,'>:raw',$f or die; $ok=print $o chr(65+$s%26) x 1048576; $ok=close($o)&&$ok }
 else { open my $o,'>',$f or die; close $o; if($op==1){$ok=truncate($f,1048576)} elsif($op==2){system("addattr -t raw -f /tmp/sp.attr big $f");$ok=$?==0} else {unlink "$d/l$k";$ok=symlink('y' x 400,"$d/l$k")} }
 $bad++ if !$ok; $s++ } system('sync'); print "mixsteps $s failed $bad\n"; system("rm -rf $d/v* $d/l* $d/s"); system('sync'); print "SPEED-END\n";
