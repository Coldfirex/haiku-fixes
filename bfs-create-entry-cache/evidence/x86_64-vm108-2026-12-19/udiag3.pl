# where does a silent B_ERROR from open() come from
my $f = shift; local $/; open my $h, '<', $f or die; my $s = <$h>; close $h; my $n = 0;
if ($f =~ /vfs\.cpp$/) {
  $n += $s =~ s{(\tif \(dir->mount->entry_cache\.Lookup\(dir->id, name, id, missing\)\) \{\n)\t\treturn missing \? B_ENTRY_NOT_FOUND\n\t\t\t: get_vnode\(dir->device, id, _vnode, true, false\);\n}{$1\t\tif (missing)\n\t\t\treturn B_ENTRY_NOT_FOUND;\n\t\tstatus_t udiagStatus = get_vnode(dir->device, id, _vnode, true, false);\n\t\tif (udiagStatus != B_OK)\n\t\t\tdprintf("udiag: cache hit \\"%s\\" id %" B_PRIdINO " get_vnode: %s (%" B_PRId32 ")\\n", name, id, strerror(udiagStatus), udiagStatus);\n\t\treturn udiagStatus;\n};
  $n += $s =~ s{(\tstatus_t status = fd_and_path_to_vnode\(fd, path, traverse, vnode,\n\t\t&parentID, kernel\);\n)(\tif \(status != B_OK\)\n\t\treturn status;\n\n\t// open the vnode\n\tint newFD = open_vnode\(vnode.Get\(\), openMode, kernel\);\n)}{$1\tif (status == B_ERROR)\n\t\tdprintf("udiag: file_open path_to_vnode B_ERROR \\"%s\\"\\n", path);\n$2\tif (newFD == B_ERROR)\n\t\tdprintf("udiag: file_open open_vnode B_ERROR \\"%s\\"\\n", path);\n};
  die "$f: $n edits" unless $n == 2;
} elsif ($f =~ /BPlusTree\.cpp$/) {
  $n += $s =~ s~\t\t\} else if \(nextOffset == nodeOffset\)\n\t\t\tRETURN_ERROR\(B_ERROR\);\n~\t\t} else if (nextOffset == nodeOffset) {\n\t\t\tdprintf("udiag: tree loop at node %" B_PRIdOFF "\\n", nodeOffset);\n\t\t\tRETURN_ERROR(B_ERROR);\n\t\t}\n~g;
  die "$f: $n edits" unless $n >= 2;
}
open $h, '>', $f or die; print $h $s; close $h; print "ok $f\n";
