# Inserts the DIAG t153 trace into BlockAllocator.cpp (not for submission).
local $/; my $s = <STDIN>; open(my $f, '<', $ARGV[0]) or die; my $t = <$f>;
$s =~ s/(\n\/\/\t#pragma mark -\n)/$t$1/ or die "anchor top";
$s =~ s/(BlockAllocator::Free\(Transaction& transaction, block_run run\)\n\{\n\tRecursiveLocker lock\(fLock\);\n)/$1\tDIAG_RECORD(fVolume, 'F', run, transaction.ID(), 0);\n/ or die "Free";
$s =~ s/\treturn AllocateBlocks\(transaction, group, 0, 1, 1, run\);\n/\tstatus_t diagStatus = AllocateBlocks(transaction, group, 0, 1, 1, run);\n\tif (diagStatus == B_OK)\n\t\tDIAG_RECORD(fVolume, 'i', run, transaction.ID(), 0);\n\treturn diagStatus;\n/ or die "ForInode";
$s =~ s/\treturn AllocateBlocks\(transaction, group, start, numBlocks, minimum, run\);\n/\tstatus_t diagStatus = AllocateBlocks(transaction, group, start, numBlocks,\n\t\tminimum, run);\n\tif (diagStatus == B_OK)\n\t\tDIAG_RECORD(fVolume, 'A', run, transaction.ID(), inode->ID());\n\treturn diagStatus;\n/ or die "Allocate";
$s =~ s/(\tfVolume->SuperBlock\(\)\.used_blocks\n\t\t= HOST_ENDIAN_TO_BFS_INT64\(fVolume->UsedBlocks\(\) \+ run\.Length\(\)\);\n\n\treturn B_OK;\n\}\n\n\nstatus_t\nBlockAllocator::Free)/\tDIAG_RECORD(fVolume, 'R', run, transaction.ID(), 0);\n$1/ or die "BlockRun";
print $s;
