local $/; my $s = <STDIN>;
$s =~ s/(\t\t\t\t\t\t\(d & \(1UL << bit\)\) != 0 \? 0 : 1\);\n)/$1\t\t\t\t\tbfs_diag_dump_block((b * wordsPerBlock + w) * 32 + bit);\n/ or die "dump";
$s =~ s/(\nstruct check_index \{|\nCheckVisitor::CheckVisitor)/\nextern void bfs_diag_dump_block(off_t block);\n$1/ or die "decl";
print $s;
