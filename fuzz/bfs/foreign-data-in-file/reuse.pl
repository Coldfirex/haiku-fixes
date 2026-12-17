# reuse.pl setup|run|check <dir>: can a hard reset leave a file with another file's data?
# setup: 60 files of 4 MiB "A", synced, the rest of the volume filled up to about 150 MiB. run: replaces them by rename with 3 MiB files "N" and writes "B" files
# into the space that becomes free, until the reset. check: an old file (4 MiB) that is still there must hold only its own pages.
use strict; my ($m,$d)=@ARGV; my $P=4096; $|=1;
sub pg { my($t,$f,$p)=@_; my $s=sprintf("%s file %d page %d|",$t,$f,$p); return substr($s x 400,0,$P) }
sub wr { my($n,$t,$f,$mb)=@_; open my $h,'>:raw',$n or return 0; for my $p (0..$mb*256-1){ print $h pg($t,$f,$p) or return 0 } close $h or return 0; return 1 }
if($m eq 'setup'){ wr("$d/a$_",'A',$_,4) or die "setup: $!" for 0..59; my $i=0; my $one='F' x 1048576;
	while(1){ my($f)=`df $d`=~/Free Blocks:.*\((\d+) blocks/; my($bs)=`df $d`=~/Block Size:.*\((\d+) byte/; $bs||=2048; last if !defined $f || $f*$bs<($ENV{FREE}||150)*1048576; open my $h,'>:raw',"$d/fill$i" or last; $i++; for(1..50){ print $h $one or last } close $h; system('sync') if $i%10==0 } system('sync'); system('sync'); print "setup done, $i fillers\n"; print grep(/Free Blocks/, `df $d`) }
elsif($m eq 'run'){ print "RUNNING\n"; my $r=0; while(1){ for my $f (0..59){ if($r==0){ wr("$d/n$f",'N',$f,3); rename("$d/n$f","$d/a$f") } wr("$d/b".($f%30),'B',$r*60+$f,4) } $r++ } }
else { my($old,$new,$gone,$bad)=(0,0,0,0); for my $f (0..59){ my $n="$d/a$f"; if(!-e $n){ $gone++; next } if(-s $n != 4*1048576){ $new++; next } $old++; open my $h,'<:raw',$n or next; my($w,$ex)=(0,''); for my $p (0..1023){ my $b; read($h,$b,$P); if($b ne pg('A',$f,$p)){ $w++; $ex||="page $p: ".substr($b,0,24) } } if($w){ $bad++; $ex=~s/[^\x20-\x7e]/./g; print "a$f: OLD FILE, $w of 1024 pages hold other data, $ex\n" if $bad<=4 } }
	print "old files $old, replaced $new, gone $gone, OLD FILES WITH FOREIGN DATA $bad\n" }
