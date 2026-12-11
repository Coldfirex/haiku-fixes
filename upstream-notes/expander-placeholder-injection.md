# Expander: shell command injection through rule placeholders

Status: fixed in RenkuOS PR #1192 (commit "Expander: substitute rule
placeholders in one pass", 399337a774). Not reported to Haiku yet.
Haiku master (91410713bc) has the same code.

## What happens

`ExpanderThread::ReplacePlaceHolders()` (src/apps/expander/ExpanderThread.cpp)
substitutes each placeholder over the whole command, one after the other,
and the legacy `%s` last. A value that has already been put in is scanned
again for later placeholders.

A file named `x%s;touch PWNED;#.gz` gets the quoted input path inserted
inside the already-quoted file name. That ends the quoting, and
`touch PWNED` runs when the file is expanded with the `.gz` rule from
Haiku bf3938dd4a. A file name containing `%output_dir%` (or another
later placeholder) is rewritten the same way.

`%output_file%` also takes the extension off the whole `output_dir/name`
string. A file without an extension, expanded into `/boot/home/my.dir`,
becomes `/boot/home/my`, outside the chosen folder.

## Evidence

Harness hf/review-round-2026-12-11 (rphtest.cpp; old and new function
built with stubs, `echo %s %output_file%` run with /bin/sh):
old code 3 failures (command runs; spliced path; `.../my`), new code 0,
on x86_64, x86_gcc2 (gcc 2.95.3) and x86 (gcc 15).

## For an upstream report

- Haiku ticket: Expander, "rule placeholders are substituted again inside
  file names (command injection)".
- Cite bf3938dd4a (the .gz/.bz2 rules that use %output_file%) and the
  RenkuOS fix as a possible patch.
