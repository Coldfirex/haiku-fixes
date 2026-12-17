# fulld.pl <dir> <seconds>: nearly full volume; every step first deletes a 1 MiB file, then needs at most that much. Any "no space" is a false one.
use strict; my($d,$T)=@ARGV; $|=1; my %bad; my %n; my $M='x' x 1048576; my $V=30;
sub wr { my($f,$c,$k)=@_; open my $h,'>:raw',$f or return 0; print $h (chr(65+$c%26) x 1048576) or return 0; close $h or return 0; return 1 }
open my $a,'>:raw','/tmp/fd.attr'; print $a 'A' x 204800; close $a;
wr("$d/v$_",$_) or die "setup" for 0..$V-1; my $i=0; while(1){ open my $h,'>:raw',"$d/fill$i" or last; my $ok=1; for(1..20){ print $h $M or do{$ok=0;last} } close $h or $ok=0; $i++; last if !$ok } system('sync'); unlink "$d/fill".($i-1); system('sync');
for my $j (0..200){ open my $h,'>:raw',"$d/small$j" or last; print $h $M or last; close $h or last; my($f)=`df $d`=~/Free Blocks:.*\((\d+) blocks/; last if $f*2048 < 5*1048576 } system('sync'); print "setup done: ",(`df $d`=~/(Free Blocks:.*)/)[0],"\n";
my %c; my $e=time+$T; my $s=0; while(time<$e){ my $k=$s%$V; my $f="$d/v$k"; unlink $f; my $t=(qw(data trunc attr link))[$s%4]; $n{$t}++; my $ok; $!=0;
	if($t eq 'data'){ $ok=wr($f,$s); $c{$k}=$ok?$s:undef }
	else { delete $c{$k}; open my $h,'>',$f or do{ $bad{"create $!"}++; $s++; next }; close $h;
		if($t eq 'trunc'){ $ok=truncate($f,1048576) } elsif($t eq 'attr'){ my $o=`addattr -t raw -f /tmp/fd.attr big $f 2>&1`; $ok=($?==0); print "attr: $o" if !$ok && !$bad{attr} } else { unlink "$d/l$k"; $ok=symlink('y' x 400,"$d/l$k") } }
	if(!$ok){ print "step $s $t failed: $!\n" if !$bad{$t}; $bad{$t}++ } $s++ }
system('sync'); my $w=0; for my $k (keys %c){ next if !defined $c{$k}; open my $h,'<:raw',"$d/v$k" or do{$w++;next}; local $/; my $b=<$h>; $w++ if $b ne chr(65+$c{$k}%26) x 1048576 }
print "RESULT steps $s (",join(' ',map{"$_ $n{$_}"}sort keys %n),"), false no space: ",join(' ',map{"$_ $bad{$_}"}sort keys %bad)||'none',", wrong contents $w\n";
