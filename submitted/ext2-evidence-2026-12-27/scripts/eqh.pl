# Prints names for an ext4 directory with 4 KB blocks: the 127th and 128th
# name in the order of their half MD4 hashes have the same hash.
use strict; use warnings; use integer;
my $seedhex = shift; my $low = 126; my $highCount = 126;
($low, $highCount) = ($1, $2) if @ARGV && $ARGV[0] =~ m{^(\d+)-(\d+)$} && shift;
my @seed = unpack("V4", pack("H*", $seedhex));
sub M { $_[0] & 0xffffffff }
sub rol { my ($x, $s) = @_; $x &= 0xffffffff; M(($x << $s) | ($x >> (32 - $s))) }
sub hash {
	my ($name) = @_; my $len = length $name; # up to 32 characters
	my $pad = $len | ($len << 8); $pad |= $pad << 16; $pad &= 0xffffffff;
	my @in; my $val = $pad; my $num = 8;
	for my $i (0 .. $len - 1) {
		$val = $pad if $i % 4 == 0;
		$val = M(ord(substr($name, $i, 1)) + M($val << 8));
		if ($i % 4 == 3) { push @in, $val; $val = $pad; $num--; }
	}
	push @in, $val if --$num >= 0;
	while (--$num >= 0) { push @in, $pad }
	my ($a, $b, $c, $d) = @seed;
	my $F = sub { $_[2] ^ ($_[0] & ($_[1] ^ $_[2])) };
	my $G = sub { M(($_[0] & $_[1]) + (($_[0] ^ $_[1]) & $_[2])) };
	my $H = sub { $_[0] ^ $_[1] ^ $_[2] };
	my @r = ([$F, 0, [3, 7, 11, 19], [0 .. 7]],
		[$G, 0x5A827999, [3, 5, 9, 13], [1, 3, 5, 7, 0, 2, 4, 6]],
		[$H, 0x6ED9EBA1, [3, 9, 11, 15], [3, 7, 2, 6, 1, 5, 0, 4]]);
	my @v = ($a, $b, $c, $d);
	for my $r (@r) {
		my ($f, $k, $s, $o) = @$r;
		for my $i (0 .. 7) {
			my $t = (0, 3, 2, 1)[$i % 4];
			my @w = map { $v[($t + $_) % 4] } 0 .. 3;
			$v[$t] = rol(M($w[0] + $f->(@w[1 .. 3]) + $in[$o->[$i]] + $k),
				$s->[$i % 4]);
		}
	}
	return M($seed[1] + $v[1]) & ~1 & 0xffffffff;
}
if (@ARGV) { printf "%s %08x\n", $_, hash($_) for @ARGV; exit }
my (%seen, @pair, @all);
for my $i (0 .. 400000) {
	my $n = sprintf "n%07d", $i; my $h = hash($n);
	push @all, [$h, $n] if $i < 2000;
	if (exists $seen{$h} && $h > 0x40000000 && $h < 0xc0000000) {
		@pair = ($h, $seen{$h}, $n); last if $i > 2000;
	}
	$seen{$h} = $n;
}
die "no pair" unless @pair;
my @low = grep { $_->[0] < $pair[0] } @all;
my @high = grep { $_->[0] > $pair[0] } @all;
die "too few" if @low < $low || @high < $highCount;
printf STDERR "pair %08x %s %s\n", @pair;
print "$_\n" for (map({ $_->[1] } @low[0 .. $low - 1]), $pair[1], $pair[2],
	map({ $_->[1] } @high[0 .. $highCount - 1]));
