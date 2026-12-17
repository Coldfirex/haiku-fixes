# TEST ONLY: a delay before the early close, and a short one in close() of a file that is open in another slot
local $/; open F,$ARGV[0] or die; $_=<F>; close F;
my $d='dprintf("FDRACE2: early close of %p\n", descriptor);@snooze(500000);@';
(my $a=$d)=~s/@/\n\t\t/g; (my $b=$d)=~s/@/\n\t\t\t/g;
(s|(\t\t// currently accessing this descriptor\)\n\n\t\t)|$1$a| || s|(\t\t\t// descriptor\)\. We still own our reference\.\n\t\t\t)|$1$b|) or die "no place for delay 1";
s|(\n\tclose_fd\(context, descriptor\);\n\tput_fd\(descriptor\);\n\t\t// the reference associated with the slot)|\n\tif (fd_is_file(descriptor) && atomic_get(&descriptor->open_count) > 1)\n\t\tsnooze(20000);\n$1| or die "no place for delay 2";
open F,">$ARGV[0]"; print F $_;
