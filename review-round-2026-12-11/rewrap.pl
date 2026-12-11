#!/usr/bin/perl
# rewrap.pl: rewrap the body paragraphs of a commit message (stdin) to 72 columns; subject, trailers,
# indented lines and bullets are left alone.
local $/; my $m = <STDIN>; $m =~ s/\r//g; my @p = split /\n\n/, $m; my @o;
for my $i (0..$#p) {
	my $t = $p[$i];
	if ($i == 0 || $t =~ /^[ \t*-]|^[A-Za-z-]+: /m) { push @o, $t; next; }
	my @w = split /\s+/, $t; my ($l, @lines) = ("");
	for my $w (@w) { if (length($l) && length($l) + 1 + length($w) > 72) { push @lines, $l; $l = $w; } else { $l = length($l) ? "$l $w" : $w; } }
	push @lines, $l; push @o, join("\n", @lines);
}
print join("\n\n", @o); print "\n";
