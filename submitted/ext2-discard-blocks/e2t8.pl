# e2t7.pl <mode> <mount point> <state file>: helper of e2fail.sh/e2many.sh
use strict; my ($mode, $m, $st) = @ARGV; $| = 1;
sub chunk { my ($f, $o, $n) = @_; my $s = sprintf("%06d:%010d|", $f, $o); substr($s x int($n / length($s) + 1), 0, $n) }
sub put { my ($f, $o, $n) = @_; my $p = "$m/f$f"; open(my $h, "+<", $p) or die "open $p: $!"; sysseek($h, $o, 0); my $w = syswrite($h, chunk($f, $o, $n)); my $e = "$!"; close($h); return defined($w) ? ($w, "") : (0, $e) }
sub save { my ($s) = @_; open(my $h, ">", $st) or die; print $h "$_ @{$s->{$_}}\n" for sort { $a <=> $b } keys %$s; close($h) }
if ($mode eq "make") { for (1..40) { open(my $h, ">", "$m/f$_") or die "create f$_: $!"; close($h) } }
elsif ($mode eq "fill") { # append 64 KB pieces to all files until the volume is full, empty every other file, fill again
	my %s = map { $_ => [] } 1..40; my ($full, $bad) = (0, 0);
	for my $round (1, 2) { my %done; my $i = 0;
		while (keys(%done) < 40) { my $f = $i++ % 40 + 1; next if $done{$f}; my $o = @{$s{$f}} * 65536; my ($w, $e) = put($f, $o, 65536);
			if ($w == 65536) { push @{$s{$f}}, $o } else { $done{$f} = 1; $full++; $bad++ if (-s "$m/f$f" || 0) != $o + $w; if ($w) { truncate("$m/f$f", $o) or die "truncate: $!" } } }
		print "round $round: ", scalar(map { @{$s{$_}} } keys %s), " pieces of 64 KB, $full writes refused, $bad wrong sizes after that\n";
		if ($round == 1) { for (grep { $_ % 2 } 1..40) { truncate("$m/f$_", 0) or die "truncate: $!"; $s{$_} = [] } } }
	save(\%s); exit($bad ? 1 : 0) }
elsif ($mode eq "rename") { # rename two files over each other's names while the other files grow and shrink
	my $pid = fork(); if (!$pid) { my $n = 0; for (1..400) { rename("$m/ra", "$m/rb") && rename("$m/rb", "$m/ra") && $n++ } print "renamed $n times\n"; exit($n == 400 ? 0 : 1) }
	my $n = 0; for (1..400) { my $f = $_ % 40 + 1; my $p = "$m/f$f"; my $o = -s $p; my ($w) = put($f, $o, 65536); truncate($p, $o) or die "truncate: $!"; $n++ if $w } waitpid($pid, 0); my $r = $?; print "wrote $n times\n"; exit($r || !$n ? 1 : 0) }
elsif ($mode eq "fail") { # small changes that are still delayed, then one write whose log write fails
	for (1..40) { my ($w, $e) = put($_, 0, 20000); $w == 20000 or die "write f$_: $e" }
	-e "$m/e2-fail-next.$$"; my ($w, $e) = put(7, 65536, 262144); print "the write with the failed log: ", $w ? "worked, $w" : "refused, $e", "\n"; exit($w ? 1 : 0) }
elsif ($mode eq "check20") { my $n = 0; for (1..40) { open(my $h, "<", "$m/f$_") or next; my $x = ""; sysread($h, $x, 400000); close($h); if (substr($x, 0, 20000) eq chunk($_, 0, 20000)) { $n++; print "note: f$_ reads ", length($x), " bytes\n" if length($x) != 20000 } else { print "f$_: ", length($x), " bytes, wrong\n" } } print "$n\n" }
elsif ($mode eq "check") { my ($n, $all) = (0, 0); open(my $h, "<", $st) or die; while (<$h>) { my ($f, @o) = split; $all++; open(my $g, "<", "$m/f$f") or next; my $ok = (-s $g) == @o * 65536; for (@o) { my $x = ""; sysread($g, $x, 65536); $ok = 0 if $x ne chunk($f, $_, 65536) } close($g); $ok ? $n++ : print "f$f wrong\n" } print "$n of $all\n" }
elsif ($mode eq "reload") { # the log write and then reading the counts fail; the next change is refused, the one after it works
	for (1..40) { my ($w, $e) = put($_, 0, 20000); $w == 20000 or die "write f$_: $e" }
	-e "$m/e2-fail-reload.$$"; -e "$m/e2-fail-next.r$$"; my @r; for (1..3) { my ($w, $e) = put(9, 65536, 262144); print "write $_: ", $w || $e, "\n"; push @r, $w ? "ok" : "no" }
	truncate("$m/f9", 20000) or die "truncate: $!"; print "@r\n" }
else { die "mode?" }
