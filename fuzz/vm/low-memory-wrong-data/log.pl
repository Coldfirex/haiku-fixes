# log.pl <file_cache.cpp> <1|2>: TEST ONLY. 1: log a short transfer in read_from_file(). 2: also log pages that begin with 0 right after the read
undef $/; my($p,$l)=@ARGV; open F,'<:raw',$p or die; $_=<F>; close F;
my $c=$l<2?'':<<'X';
	if (status == B_OK && IS_USER_ADDRESS(buffer)) {
		size_t zero = 0, first = 0;
		for (size_t i = 0; i + B_PAGE_SIZE <= bufferSize; i += B_PAGE_SIZE) {
			uint64 word = 1;
			if (user_memcpy(&word, (void*)(buffer + i), sizeof(word)) == B_OK
				&& word == 0 && zero++ == 0)
				first = i;
		}
		if (zero != 0) {
			dprintf("TESTLOG zero: offset %" B_PRIdOFF " size %lu: %lu pages, "
				"first at %lu\n", offset + pageOffset, (unsigned long)bufferSize,
				(unsigned long)zero, (unsigned long)first);
		}
	}
X
my $n=s/(static status_t\nread_from_file\(.*?&vec, 1, 0, &toRead\);\n)/$1\tif (status == B_OK && toRead != bufferSize) {\n\t\tdprintf("TESTLOG short: offset %" B_PRIdOFF " asked %lu got %lu\\n",\n\t\t\toffset + pageOffset, (unsigned long)bufferSize, (unsigned long)toRead);\n\t}\n$c/s; die "pattern\n" unless $n==1;
open F,'>:raw',$p; print F $_; print "log $l in\n";
