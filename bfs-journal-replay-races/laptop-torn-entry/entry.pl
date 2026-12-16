# entry.pl <log.raw> <log block of the run array>: "disk block, log block, what the log holds"
use strict; local $/; open F,'<:raw',$ARGV[0]; my $l=<F>; my $i=$ARGV[1]; my $x=substr($l,$i*2048,2048); my($c)=unpack 'l<',$x; my @b; for my $k(0..$c-1){my($g,$s,$n)=unpack 'l<S<S<',substr($x,8+8*$k,8); push @b,map{($g<<16)+$s+$_}0..$n-1} for(0..$#b){print $b[$_],' ',($i+1+$_)%4096,"\n"}
