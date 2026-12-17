local $/; open F,$ARGV[0] or die; $_=<F>; close F;
s|(\n\t+)(// prevent this descriptor from being closed/freed again)|$1dprintf("FDRACE: early close of %p\\n", descriptor);$1snooze(1000000);$1dprintf("FDRACE: early close of %p done\\n", descriptor);\n$1$2| == 1 or die "no place for the delay"; open F,">$ARGV[0]"; print F $_;
