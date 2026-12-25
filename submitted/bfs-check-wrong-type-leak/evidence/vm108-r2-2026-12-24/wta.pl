# wta.pl <image>: clear S_ATTR in the mode of the attribute inode (S_ATTR and S_IFREG, its own inode; 2 KiB blocks,
# one allocation group; a fresh volume with one big attribute), so that it is a plain file in its attribute
# directory (a wrong type for checkfs). Prints "<changed> <attribute directory inode>".
open(F,"+<",$ARGV[0]) or die; binmode F; local $/; $d=<F>; $c=0; $dir=0;
for ($b = 0; $b + 2048 <= length($d); $b += 2048) {
	next unless substr($d,$b,4) eq pack("V",0x3bbe0ad9);
	($ag,$st)=unpack("Vv",substr($d,$b+4,6));
	next unless $ag==0 && $st==$b/2048;
	$m=unpack("V",substr($d,$b+20,4));
	next unless ($m & 0x10000000) && ($m & 0170000) == 0100000;
	seek(F,$b+20,0); print F pack("V",$m & ~0x10000000);
	($pag,$pst)=unpack("Vv",substr($d,$b+44,6)); $dir=$pst if $pag==0;
	printf STDERR "inode block %d: mode %o -> %o, parent %d\n", $b/2048, $m, $m & ~0x10000000, $pst; $c++; }
print "$c $dir";
