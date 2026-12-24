# wt.pl <image>: OR S_ATTR into the mode of the inode named wt_victim (the copy whose inode_num is its own block)
open(F,"+<",$ARGV[0]) or die; binmode F; local $/; $d=<F>; $c=0;
while ($d =~ /wt_victim/g) { $o=pos($d)-9; $b=$o-$o%2048;
	next unless substr($d,$b,4) eq pack("V",0x3bbe0ad9);
	($ag,$st)=unpack("Vv",substr($d,$b+4,6));
	next unless $ag==0 && $st==$b/2048;
	$m=unpack("V",substr($d,$b+20,4)); seek(F,$b+20,0); print F pack("V",$m|0x10000000);
	printf STDERR "inode block %d: mode %o -> %o\n", $b/2048, $m, $m|0x10000000; $c++; }
print $c;
