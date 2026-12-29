# Test DHCP server on a QEMU "socket,udp" network device. Stays silent for SILENT
# seconds after the first DISCOVER, like a switch port that isn't forwarding yet.
use strict; use IO::Socket::INET; use Time::HiRes 'time'; $|=1;
my $silent=shift; my $run=shift||150; my $mute=shift||0; my $acked=0; my $s=IO::Socket::INET->new(Proto=>'udp',LocalAddr=>'127.0.0.1',LocalPort=>5402,PeerAddr=>'127.0.0.1',PeerPort=>5403) or die "sock $!";
my @srv=(10,78,0,2); my @cli=(10,78,0,15); my ($t0,$end)=(undef,time+600); my %n=(1,'DISCOVER',3,'REQUEST',2,'OFFER',5,'ACK');
sub ck{my $d=shift;$d.="\0" if length($d)&1;my $x=0;$x+=$_ for unpack('n*',$d);$x=($x&0xffff)+($x>>16) while $x>>16;(~$x)&0xffff}
$SIG{ALRM}=sub{print "server ends\n";exit}; alarm 900;
while(1){ my $f; defined $s->recv($f,2048) or do{select undef,undef,undef,.05;next};
 if (length($f)>=42 && substr($f,12,2) eq "\x08\x06" && unpack("n",substr($f,20,2))==1 && substr($f,38,4) eq pack("C4",@srv)) { $s->send(substr($f,6,6)."\x02\0\0\0\0\x02\x08\x06".pack("nnCCn",1,0x800,6,4,2)."\x02\0\0\0\0\x02".pack("C4",@srv).substr($f,22,10).("\0"x18)); next }
 next unless length($f)>282 && substr($f,12,2) eq "\x08\x00" && ord(substr($f,23,1))==17;
 my $ihl=(ord(substr($f,14,1))&15)*4; my $u=14+$ihl; next unless unpack('n',substr($f,$u+2,2))==67;
 my $b=substr($f,$u+8); my $mac=substr($b,28,6); my ($o,$type)=(240,0);
 while($o<length $b){my $c=ord substr($b,$o,1);last if $c==255;if($c==0){$o++;next}my $l=ord substr($b,$o+1,1);$type=ord substr($b,$o+2,1) if $c==53;$o+=2+$l}
 next unless $type==1||$type==3; $t0//=time; if(time-$t0>$run){print "server ends\n";last}
 my $e=time-$t0; printf "%7.2f %s%s\n",$e,$n{$type},($e<$silent||$acked)?' (ignored)':''; next if $e<$silent||$acked; if ($mute==2&&$type==3) { next } $acked=1 if $mute==1&&$type==3;
 my $r=$type==1?2:5;
 my $op=pack('C*',99,130,83,99,53,1,$r,54,4,@srv,($mute==1?(51,4,0,0,0,200,58,4,0,0,0,30,59,4,0,0,0,170):(51,4,0,0,14,16)),1,4,255,255,255,0,3,4,@srv,255);
 my $p=pack('CCCC',2,1,6,0).substr($b,4,4).pack('nn',0,0x8000).("\0"x4).pack('C4',@cli).pack('C4',@srv).("\0"x4).$mac.("\0"x10).("\0"x192).$op;
 my $udp=pack('nnnn',67,68,8+length $p,0).$p;
 my $ip=pack('CCnnnCCnC4C4',0x45,0,20+length $udp,1,0,64,17,0,@srv,255,255,255,255); substr($ip,10,2)=pack('n',ck($ip));
 $s->send(("\xff"x6)."\x02\0\0\0\0\x02\x08\0".$ip.$udp); printf "%7.2f sent %s\n",time-$t0,$n{$r};
}
