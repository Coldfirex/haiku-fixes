# grpchk.pl <bfs directory>: TEST ONLY: after every aborted transaction, compare the info of all allocation groups with the block bitmap (volumes up to 8 GB)
local $/; sub ed { my($f,$a,$b)=@_; open my $h,'<:raw',$f or die $f; my $t=<$h>; close $h; my $n=()=$t=~/\Q$a\E/g; die "$f: $n matches: $a" if $n!=1; $t=~s/\Q$a\E/$b/; open $h,'>:raw',$f; print $h $t; close $h }
my $d=$ARGV[0];
ed("$d/BlockAllocator.h","			recursive_lock&	Lock() { return fLock; }\n","			recursive_lock&	Lock() { return fLock; }\n			void			CheckAfterAbort();\n");
ed("$d/BlockAllocator.cpp","status_t\nBlockAllocator::AllocateForInode(",'void
BlockAllocator::CheckAfterAbort()
{
	static int32 sAborts = 0, sBad = 0;
	if (fVolume->NumBlocks() * fVolume->BlockSize() > 8LL * 1024 * 1024 * 1024)
		return;
	RecursiveLocker lock(fLock);
	int32 aborts = ++sAborts;
	for (int32 i = 0; i < fNumGroups; i++) {
		AllocationGroup& group = fGroups[i];
		AllocationBlock cached(fVolume);
		int32 free = 0, first = -1, largest = 0, current = 0, bit = 0;
		for (uint32 block = 0; block < group.NumBitmapBlocks(); block++) {
			if (cached.SetTo(group, block) != B_OK)
				return;
			for (uint32 k = 0; k < cached.NumBlockBits(); k++, bit++) {
				if (cached.IsUsed(k)) {
					current = 0;
					continue;
				}
				if (first < 0)
					first = bit;
				free++;
				if (++current > largest)
					largest = current;
			}
		}
		if (free != group.fFreeBits || (first >= 0 && first < group.fFirstFree)
			|| (group.fLargestValid && largest != group.fLargestLength)) {
			if (++sBad <= 40 || sBad % 1000 == 0) {
				dprintf("GRPCHK bad %d: abort %d group %d: free %d counted %d, "
					"first %d hint %d, largest %d hint %d%s\n", (int)sBad,
					(int)aborts, (int)i, (int)free, (int)group.fFreeBits,
					(int)first, (int)group.fFirstFree, (int)largest,
					(int)group.fLargestLength,
					group.fLargestValid ? "" : " (invalid)");
			}
		}
	}
	if (aborts <= 3 || aborts % 100 == 0)
		dprintf("GRPCHK aborts %d, bad %d\n", (int)aborts, (int)sBad);
}


status_t
BlockAllocator::AllocateForInode(');
ed("$d/Journal.cpp","			// Unlocking the inodes might trigger new transactions, but we","			if (!success)\n				fVolume->Allocator().CheckAfterAbort();\n\n			// Unlocking the inodes might trigger new transactions, but we");
