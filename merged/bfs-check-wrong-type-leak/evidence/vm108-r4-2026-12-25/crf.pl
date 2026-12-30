# crf.pl <dir> <md5file>: fills the volume with 40 KiB, then 2 KiB files, then fsyncs each; prints how many
use IO::Handle; use Digest::MD5 qw(md5_hex);
my ($d,$o)=@ARGV; my (@h,@s); open(R,"<","/dev/urandom") or die; binmode R; my $i=0;
for my $kb (40,2) { for (1..1200) { my $b; read(R,$b,$kb*1024)==$kb*1024 or die; my $n="$d/n".++$i;
	open(my $f,">",$n) or last; binmode $f; my $w=syswrite($f,$b);
	if (!defined $w || $w!=$kb*1024) { close $f; unlink $n; last; }
	push @h,$f; push @s,"$i ".md5_hex($b); last if @h>=240 && $kb==40; last if @h>=480; } }
my $bad=0; for (@h) { $_->sync or $bad++; }
open(O,">",$o) or die; print O "$_\n" for @s; close O; print scalar(@s)," files fsynced, $bad fsync errors\n";
