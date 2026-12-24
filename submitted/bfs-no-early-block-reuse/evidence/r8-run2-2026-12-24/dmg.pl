# dmgX.pl <image> [<last block>]: sets the bitmap bit of the last FREE block at or below <last block> (default: the volume's last block),
# and adds 1 to used_blocks (1 KiB blocks, bitmap from block 1), so that checkfs has one block to free and writes the bitmap back.
open(F,"+<",$ARGV[0]) or die; binmode F;
seek(F,560,0); read(F,$s,16); ($nl,$nh,$ul,$uh)=unpack("VVVV",$s); $n=$nh*4294967296+$nl; $u=$uh*4294967296+$ul;
$k=defined $ARGV[1] ? $ARGV[1] : $n-1;
for (; $k >= 0; $k--) { $o=1024+int($k/8); seek(F,$o,0); read(F,$b,1); last unless ord($b) & (1<<($k%8)); }
die "no free block\n" if $k < 0;
seek(F,$o,0); print F chr(ord($b)|(1<<($k%8)));
seek(F,568,0); print F pack("VV",($u+1)%4294967296,int(($u+1)/4294967296));
printf "num_blocks %d, used_blocks %d -> %d, stray bit for free block %d (bitmap block %d): byte %02x -> %02x\n", $n, $u, $u+1, $k, int($k/8192), ord($b), ord($b)|(1<<($k%8));
