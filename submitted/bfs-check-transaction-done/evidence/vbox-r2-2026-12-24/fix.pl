open(F,"+<",$ARGV[0]) or die; binmode F; local $/; $d=<F>; $c=0;
while ($d =~ /namecheck_q1/g) { $o=pos($d)-12; $b=$o-$o%2048;
	next unless substr($d,$b,4) eq pack("V",0x3bbe0ad9);
	($ag,$st)=unpack("Vv",substr($d,$b+4,6));
	print STDERR "copy at block ".($b/2048).": inode_num ag $ag start $st\n";
	next unless $ag==0 && $st==$b/2048;
	seek(F,$o+11,0); print F "9"; $c++; }
print $c;
