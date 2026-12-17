# reuse2.pl setup|run|check <dir>: like reuse.pl, but old files are replaced one after the other during the whole run, so that on a nearly
# full volume there are still old files at the reset. setup: NA (500) synced files of 4 MiB "A", then filled up to FREE (150) MiB.
# run: replace file n by a 3 MiB "N" file (rename), rewrite one of 8 "B" files of 4 MiB, next n. check: every old file (4 MiB) that is
# still there must hold only its own pages.
use strict; my ($m,$d)=@ARGV; my $P=4096; my $NA=$ENV{NA}||500; $|=1;
sub pg { my($t,$f,$p)=@_; my $s=sprintf("%s file %d page %d|",$t,$f,$p); return substr($s x 400,0,$P) }
sub wr { my($n,$t,$f,$mb)=@_; open my $h,'>:raw',$n or return 0; for my $p (0..$mb*256-1){ print $h pg($t,$f,$p) or return 0 } close $h or return 0; return 1 }
sub fr { my $o=`df $d`; my($f)=$o=~/Free Blocks:.*\((\d+) blocks/; my($b)=$o=~/Block Size:.*\((\d+) byte/; die "df: $o" if !$f||!$b; return $f*$b/1048576 }
if($m eq 'setup'){ wr("$d/a$_",'A',$_,4) or die "setup: $!" for 0..$NA-1; my $i=0; my $one='F' x 1048576;
	while(fr()>=($ENV{FREE}||150)+50){ open my $h,'>:raw',"$d/fill$i" or last; $i++; for(1..50){ print $h $one or last } close $h; system('sync') if $i%10==0 } system('sync'); system('sync'); printf "setup done, $NA old files, $i fillers, %d MiB free\n",fr() }
elsif($m eq 'run'){ print "RUNNING\n"; my $fail=0; for my $n (0..$NA-1){ wr("$d/n$n",'N',$n,3) && rename("$d/n$n","$d/a$n") or $fail++; wr("$d/b".($n%8),'B',$n,4) or $fail++; print "$n $fail\n" if $n%10==0 } print "END $fail\n"; sleep 600 }
else { my($old,$new,$gone,$bad,$pages)=(0,0,0,0,0); for my $f (0..$NA-1){ my $n="$d/a$f"; if(!-e $n){ $gone++; next } if(-s $n != 4*1048576){ $new++; next } $old++; open my $h,'<:raw',$n or do { $bad++; next }; my($w,$ex)=(0,''); for my $p (0..1023){ my $b; read($h,$b,$P); if($b ne pg('A',$f,$p)){ $w++; $ex||="page $p: ".substr($b,0,24) } } if($w){ $bad++; $pages+=$w; $ex=~s/[^\x20-\x7e]/./g; print "a$f: OLD FILE, $w of 1024 pages hold other data, $ex\n" if $bad<=4 } }
	print "old files $old, replaced $new, gone $gone, OLD FILES WITH FOREIGN DATA $bad ($pages pages)\n" }
