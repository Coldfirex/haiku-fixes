# U diagnostics: who asks for bad ids, which inode misses its index key, what an abort reloads
my $f = shift; local $/; open my $h, '<', $f or die; my $s = <$h>; close $h; my $n = 0;
if ($f =~ /kernel_interface/) {
  $n += $s =~ s{(\t\tINFORM\(\("inode at %" B_PRIdINO " requested!\\n", id\)\);\n)}{$1\t\t{ thread_info ti; team_info tm; get_thread_info(find_thread(NULL), &ti); get_team_info(ti.team, &tm);\n\t\tdprintf("udiag: bad id %" B_PRIdINO " (0x%" B_PRIx64 ") from thread %" B_PRId32 " '%s' team '%s'\\n", id, (uint64)id, ti.thread, ti.name, tm.args); }\n};
} elsif ($f =~ /Index\.cpp/) {
  $n += $s =~ s{(\t\t\tINFORM\(\("Could not find value in index \\"%s\\"!\\n", name\)\);\n)}{$1\t\t\tdprintf("udiag: index miss \\"%s\\" inode %" B_PRIdINO " flags 0x%" B_PRIx32 " oldlen %" B_PRId32 " oldkey %" B_PRId64 "\\n", name, inode->ID(), inode->Flags(), (int32)oldLength, oldLength == 8 ? *(const int64*)oldKey : (int64)-1);\n};
} elsif ($f =~ /Inode\.cpp/) {
  $n += $s =~ s{(\t\tUpdateNodeFromDisk\(\);\n)(\n\t\t// The indices are reverted as well\n)}{$1\t\tdprintf("udiag: abort reload inode %" B_PRIdINO " flags 0x%" B_PRIx32 " magic 0x%" B_PRIx32 " size %" B_PRIdOFF " lm %" B_PRIdOFF " restore oldsize %" B_PRIdOFF " oldlm %" B_PRIdOFF "\\n", ID(), Flags(), Node().Magic1(), Size(), LastModified(), fTransactionOldSize, fTransactionOldLastModified);\n$2};
}
die "$f: no edit" unless $n == 1; open $h, '>', $f or die; print $h $s; close $h; print "ok $f\n";
