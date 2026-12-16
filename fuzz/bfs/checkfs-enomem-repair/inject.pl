# inject.pl <FileSystemVisitor.cpp>: TEST ONLY. Every inode whose ID is in a /tmp-free rule: a directory entry named "INJECT*" cannot be opened (B_BUSY), as if the VFS were freeing it
local $/; open my $h,'<:raw',$ARGV[0]; $_=<$h>; close $h;
s/(\t\t\tvnode\.SetTo\(fVolume, id\);\n\t\t\tstatus = vnode\.Get\(&inode\);\n)/$1\t\t\tif (status == B_OK && strncmp(treeName, "INJECT", 6) == 0) {\n\t\t\t\tvnode.Unset();\n\t\t\t\tstatus = B_BUSY;\n\t\t\t}\n/ or die "no match"; open $h,'>:raw',$ARGV[0]; print $h $_;
