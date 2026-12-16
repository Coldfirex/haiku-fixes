# idxdmg.pl <image> <size|name> [look]: set the array size of the first duplicate node of an index to -2, like on the laptop
use strict; my($f,$ix,$look)=@ARGV; open my $h,'+<:raw',$f or die; my $b; sub rd{sysseek $h,$_[0],0; sysread $h,$b,$_[1]; $b}
my $sb=rd(512,132); my $bs=unpack 'l<',substr($sb,40,4); my $ag=unpack 'l<',substr($sb,76,4); my $blk=sub{my($g,$s,$l)=unpack 'l<S<S<',$_[0]; (($g<<$ag)+$s,$l)};
die "not BFS" unless unpack('L<',substr($sb,32,4))==0x42465331; my $n=(-s $f)/$bs; my $ino;
for my $i(0..$n-1){my $d=rd($i*$bs,$bs); next unless unpack('L<',$d)==0x3bbe0ad9; my $m=unpack 'L<',substr($d,20,4); next unless $m&0x20000000; next unless substr($d,232)=~/\x13\0*$ix\0/s or substr($d,232,40)=~/\Q$ix\E/; next if substr($d,232,60)=~/last_mod/; $ino=$i; last}
die "no index $ix" unless defined $ino; my $d=rd($ino*$bs,$bs); my @r; for(0..11){my($s,$l)=$blk->(substr($d,72+$_*8,8)); push @r,[$s,$l] if $l}
my $pos=sub{my $o=shift; for(@r){my $len=$_->[1]*$bs; return $_->[0]*$bs+$o if $o<$len; $o-=$len} die "beyond direct range"};
my $hd=rd($pos->(0),40); die "no tree" unless unpack('L<',$hd)==0x69f6c2e8; my $ns=unpack 'L<',substr($hd,4,4); my $p=unpack 'q<',substr($hd,16,8);
my $vals=sub{my $x=rd($pos->($_[0]),$ns); my($l,$r,$o,$c,$kl)=unpack 'q<q<q<S<S<',$x; my $k=(28+$kl+7)&~7; ($r,$o,unpack "q<$c",substr($x,$k+2*$c,8*$c))};
my($r,$o,@v); while(1){($r,$o,@v)=$vals->($p); last if $o==-1; $p=$v[0]} my $cnt=0;
while(1){for(@v){my $u=unpack 'Q<',pack 'q<',$_; if(($u>>62)==2){my $a=$u&0x3ffffffffffffc00; my $c=unpack 'q<',rd($pos->($a)+16,8); print "index $ix inode $ino: duplicate node $a has $c values\n" unless $cnt++; if(!$look){sysseek $h,$pos->($a)+16,0; syswrite $h,pack('q<',-2); print "set to -2\n"; close $h; exit 0}}} last if $r==-1; ($r,$o,@v)=$vals->($r)}
print "duplicate nodes: $cnt\n"; exit($look?0:1);
