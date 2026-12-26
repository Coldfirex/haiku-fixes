# crc.pl <dir> <md5file>: compares the files with the list
use Digest::MD5; my ($d,$o)=@ARGV; my ($n,$bad,$miss)=(0,0,0); open(O,"<",$o) or die;
while (<O>) { my ($i,$m)=split; $n++; open(my $f,"<","$d/n$i") or do { $miss++; next }; binmode $f;
	my $x=Digest::MD5->new->addfile($f)->hexdigest; if ($x ne $m) { $bad++; seek($f,0,0); read($f,my $b,4096);
	print "n$i changed, inode magic in it: ", (index($b,pack("V",0x3bbe0ad9))>=0?"yes":"no"), "\n" if $bad<=3; } }
print "CRASH RESULT: $bad of $n fsynced files changed, $miss missing\n";
