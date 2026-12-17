# leak.pl open <dir>: 100 files of 1 MiB, synced, deleted while open, synced; keeps them open
# leak.pl nospace <dir> <secs>: volume with 150 MiB free; write and delete 100 MiB in 4 MiB files again and again, count false "no space"
use strict; $|=1; my($m,$d,$t)=@ARGV; my $one='x' x 1048576;
if($m eq 'open'){ my @h; for(0..99){ open $h[$_],'+>:raw',"$d/o$_" or die "open: $!"; print {$h[$_]} $one; $h[$_]->flush } system('sync'); unlink "$d/o$_" for 0..99; system('sync'); print "DELETED OPEN\n"; sleep 600 }
else { use IO::Handle; my($ok,$bad,$r)=(0,0,0); my %e; my $end=time+$t; while(time<$end){ for my $f (0..24){ my $n="$d/w$f"; my $w=1; if(open my $h,'>:raw',$n){ for(1..4){ print $h $one or $w=0 } $h->flush or $w=0; if(!close $h){ $w=0 } } else { $w=0 } if($w){$ok++}else{$bad++; $e{"$!"}++} } unlink "$d/w$_" for 0..24; $r++ } print "rounds $r, files ok $ok, FAILED $bad ".join(' ',map{"[$_: $e{$_}]"}keys %e)."\n" }
