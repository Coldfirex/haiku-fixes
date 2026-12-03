#!/usr/bin/perl
# Generates the kActionReload HVIF: a clockwise circular arrow, styled like
# kActionBack (same three styles and shapes: shadow, dark green outline,
# green gradient fill). Coordinates are in the icon's 64-unit space before
# the shapes' translation, like the Back icon (which spans 2..40).
use strict; use warnings; use POSIX qw(floor);
my $PI = 4 * atan2(1, 1);
my ($cx, $cy) = (21, 21);
my ($ro, $ri) = (19, 10.5);          # ring outer/inner radius
my ($start, $end) = (-15, 235);   # arc, degrees, clockwise (y down)
my ($hout, $hin, $tipr, $tipa) = (23, 5, 14.5, 300);
my @p;
sub pt { my ($r, $a) = @_; my $t = $a * $PI / 180;
	return [$cx + $r * cos($t), $cy + $r * sin($t)]; }
for (my $a = $start; $a <= $end + 0.01; $a += 12.5) { push @p, pt($ro, $a); }
push @p, pt($hout, $end), pt($tipr, $tipa), pt($hin, $end);
for (my $a = $end; $a >= $start - 0.01; $a -= 12.5) { push @p, pt($ri, $a); }
my ($minx, $miny, $maxx, $maxy) = (99, 99, -99, -99);
for (@p) { $minx = $_->[0] if $_->[0] < $minx; $maxx = $_->[0] if $_->[0] > $maxx;
	$miny = $_->[1] if $_->[1] < $miny; $maxy = $_->[1] if $_->[1] > $maxy; }
printf STDERR "points %d, bbox x %.2f..%.2f y %.2f..%.2f\n", scalar @p, $minx, $maxx, $miny, $maxy;
sub coord { my $v = shift; my $n = floor(($v + 128) * 102 + 0.5);
	return sprintf("%02X%02X", 0x80 | ($n >> 8), $n & 0xff); }
my $hex = "6E636966";                                   # 'ncif'
$hex .= "03" . "040066" . "03005900"                    # shadow, outline
	. "020006020000003C6000C000000000004C000048A0000080FF80FF00B300"; # gradient
$hex .= "01" . "0A" . sprintf("%02X", scalar @p);       # 1 path, closed, lines
$hex .= coord($_->[0]) . coord($_->[1]) for @p;
$hex .= "03"
	. "0A000100302C2C0117832204"                        # shadow stroke
	. "0A010100302A2A0117832204"                        # outline stroke
	. "0A020100202A2A";                                  # gradient fill
my @lines = ($hex =~ /(.{1,64})/g);
print "resource(205, \"kActionReload\") #'VICN' array {\n";
print "\t\$\"$_\"\n" for @lines;
print "};\n";
