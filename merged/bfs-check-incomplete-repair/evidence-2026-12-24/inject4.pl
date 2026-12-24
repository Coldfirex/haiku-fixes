# inject4.pl <src root>: TEST ONLY, for the #1959 review cases. On top of inject.pl (INJECT* never opens, INJLATE*
# not while the indices are rebuilt): (1) on a volume named "injroot" the root directory's B+tree cannot be opened while
# the indices are rebuilt (the first Next() of StartIndexPass()); (2) an entry named "INJIDX*" cannot be added to a
# rebuilt index (B_NO_MEMORY).
local $/; my $r=$ARGV[0];
my $f="$r/src/add-ons/kernel/file_systems/bfs/FileSystemVisitor.cpp"; open my $h,'<:raw',$f or die; $_=<$h>; close $h;
s/(\t\t\t\tBPlusTree\* tree = inode->Tree\(\);\n)/$1\t\t\t\tif (fFlags == VISIT_REGULAR && inode == fVolume->RootNode()\n\t\t\t\t\t&& strcmp(fVolume->Name(), "injroot") == 0)\n\t\t\t\t\ttree = NULL;\n/ or die "no tree match";
open $h,'>:raw',$f; print $h $_; close $h;
$f="$r/src/add-ons/kernel/file_systems/bfs/CheckVisitor.cpp"; open $h,'<:raw',$f or die; $_=<$h>; close $h;
s/(\t\t\tstatus = _AddInodeToIndex\(inode\);\n)/\t\t\tif (treeName != NULL && strncmp(treeName, "INJIDX", 6) == 0)\n\t\t\t\tstatus = B_NO_MEMORY;\n\t\t\telse\n$1/ or die "no index match";
open $h,'>:raw',$f; print $h $_; close $h;
