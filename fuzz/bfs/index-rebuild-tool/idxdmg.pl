# idxdmg.pl <image> <size|name> [look]: set the array size of the first duplicate node of an index to -2, like on the laptop
# works without 64 bit integers in perl: Q() returns numbers, a duplicate link as "D<offset>"
use strict; sub Q{my @w=unpack "L<*",$_[0]; my @o; while(@w){my($l,$u)=splice @w,0,2; push @o,($u>>30)==2?"D".(($u&0x3fffffff)*4294967296+$l-$l%1024):$u>=2147483648?-((4294967295-$u)*4294967296+(4294967295-$l)+1):$u*4294967296+$l} wantarray?@o:$o[0]}
my($f,$ix,$look)=@ARGV; my $fo=($look//"") eq "foreign"; $look=0 if $fo; open my $h,'+<:raw',$f or die; my $b; sub rd{sysseek $h,$_[0],0; sysread $h,$b,$_[1]; $b}
my $sb=rd(512,132); my $bs=unpack 'l<',substr($sb,40,4); my $ag=unpack 'l<',substr($sb,76,4); my $blk=sub{my($g,$s,$l)=unpack 'l<S<S<',$_[0]; (($g<<$ag)+$s,$l)};
die "not BFS" unless unpack('L<',substr($sb,32,4))==0x42465331; my $ino; my($xb)=$blk->(substr($sb,124,8)); my $xi=rd($xb*$bs,$bs); my @xr; for(0..11){my($s,$l)=$blk->(substr($xi,72+$_*8,8)); push @xr,map{$s+$_}0..$l-1 if $l} my $xp=sub{my $o=shift; $xr[int($o/$bs)]*$bs+$o%$bs};
{ my $no=Q(substr(rd($xp->(0),40),16,8)); my $lf=0; while($no>=0){ my $xn=rd($xp->($no),1024); my($l,$r,$o)=Q(substr($xn,0,24)); my($c,$kl)=unpack "S<S<",substr($xn,24,4); my $ko=(28+$kl+7)&~7; my @e=unpack "S<$c",substr($xn,$ko,2*$c); my @v=Q(substr($xn,$ko+2*$c,8*$c)); if($o!=-1){$no=$v[0]; next} my $s=0; for(0..$#e){my $k=substr($xn,28+$s,$e[$_]-$s); $s=$e[$_]; $ino=$v[$_] if $k eq $ix} $no=$r } }
die "no index $ix" unless defined $ino; my $d=rd($ino*$bs,$bs); my @r; for(0..11){my($s,$l)=$blk->(substr($d,72+$_*8,8)); push @r,[$s,$l] if $l}
my $pos=sub{my $o=shift; for(@r){my $len=$_->[1]*$bs; return $_->[0]*$bs+$o if $o<$len; $o-=$len} die "beyond direct range"};
my $hd=rd($pos->(0),40); die "no tree" unless unpack('L<',$hd)==0x69f6c2e8; my $ns=unpack 'L<',substr($hd,4,4); my $p=Q(substr($hd,16,8));
my $vals=sub{my $x=rd($pos->($_[0]),$ns); my($l,$r,$o)=Q(substr($x,0,24)); my($c,$kl)=unpack "S<S<",substr($x,24,4); my $k=(28+$kl+7)&~7; ($r,$o,Q(substr($x,$k+2*$c,8*$c)))};
if($fo){ my @bl=map{my($s,$l)=@$_; $s..$s+$l-1}@r; my $used=int(Q(substr($hd,32,8))/$bs); $used=@bl if $used>@bl; my $src=0; my $done=0; for my $i(1..8){ my $t=int($used*$i/9); next if $t<1||int($p/$bs)==$t; my $x; do{$src++; $x=rd(($ino+400+$src)*$bs,$bs)}until unpack("L<",$x)==0x3bbe0ad9||$src>20000; sysseek $h,$bl[$t]*$bs,0; syswrite $h,$x; $done++ } print "index $ix inode $ino: $done of $used blocks replaced by inodes of other files\n"; close $h; exit 0}
my($r,$o,@v); while(1){($r,$o,@v)=$vals->($p); last if $o==-1; $p=$v[0]} my $cnt=0;
while(1){for(@v){if(/^D(.*)/){my $a=$1; my $c=Q(rd($pos->($a)+16,8)); print "index $ix inode $ino: duplicate node $a has $c values\n" unless $cnt++; if(!$look){sysseek $h,$pos->($a)+16,0; syswrite $h,pack('L<L<',0xfffffffe,0xffffffff); print "set to -2\n"; close $h; exit 0}}} last if $r==-1; ($r,$o,@v)=$vals->($r)}
print "duplicate nodes: $cnt\n"; exit($look?0:1);
