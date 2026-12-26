# xl.pl <image> <from> <to>: copies the data stream of inode <from> to inode <to>: both files own the same blocks (2 KiB blocks)
open(F,"+<",$ARGV[0]) or die; binmode F; local $/; $d=<F>; my %b;
for my $n (@ARGV[1,2]) { while ($d =~ /\Q$n\E/g) { my $o=pos($d)-length($n); my $b=$o-$o%2048;
	next unless substr($d,$b,4) eq pack("V",0x3bbe0ad9); my ($ag,$st)=unpack("Vv",substr($d,$b+4,6));
	next unless $ag==0 && $st==$b/2048; $b{$n}=$b; } defined $b{$n} or die "no inode $n"; }
seek(F,$b{$ARGV[2]}+72,0); print F substr($d,$b{$ARGV[1]}+72,144); close F; print "1";
