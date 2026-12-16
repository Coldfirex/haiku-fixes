# nospc.pl <bfs directory>: TEST ONLY: log why "device full" is returned (volumes up to 8 GB)
local $/; my $d=$ARGV[0];
sub ed { my($f,$a,$b)=@_; open my $h,'<:raw',$f or die $f; my $t=<$h>; close $h; my $n=()=$t=~/\Q$a\E/g; die "$f: $n matches: $a" if $n!=1; $t=~s/\Q$a\E/$b/; open $h,'>:raw',$f; print $h $t; close $h }
ed("$d/BlockAllocator.cpp","	if (bestLength < minimum)\n		return B_DEVICE_FULL;\n",'	if (bestLength < minimum) {
		static int32 sCount = 0;
		if (fVolume->NumBlocks() * fVolume->BlockSize() <= 8LL * 1024 * 1024 * 1024
			&& ++sCount <= 60) {
			int32 counted = 0, full = 0, valid = 0, largest = 0;
			for (int32 i = 0; i < fNumGroups; i++) {
				counted += fGroups[i].fFreeBits;
				full += fGroups[i].IsFull();
				valid += fGroups[i].fLargestValid;
				if (fGroups[i].fLargestValid && fGroups[i].fLargestLength > largest)
					largest = fGroups[i].fLargestLength;
			}
			dprintf("NOSPC alloc: best %d, min %d, max %d, volume free %lld, groups free %d, "
				"%d groups, %d full, %d valid, largest %d\n", (int)bestLength, minimum,
				maximum, (long long)fVolume->FreeBlocks(), (int)counted,
				(int)fNumGroups, (int)full, (int)valid, (int)largest);
		}
		return B_DEVICE_FULL;
	}
');
ed("$d/Inode.cpp","	if (blocksNeeded > fVolume->FreeBlocks())\n		return B_DEVICE_FULL;\n",'	if (blocksNeeded > fVolume->FreeBlocks()) {
		static int32 sCount = 0;
		if (fVolume->NumBlocks() * fVolume->BlockSize() <= 8LL * 1024 * 1024 * 1024
			&& ++sCount <= 60) {
			dprintf("NOSPC grow: inode %lld size %lld -> %lld, need %lld, volume free %lld\n",
				(long long)ID(), (long long)data->Size(), (long long)size,
				(long long)blocksNeeded, (long long)fVolume->FreeBlocks());
		}
		return B_DEVICE_FULL;
	}
');
