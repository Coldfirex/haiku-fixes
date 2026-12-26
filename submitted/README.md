# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| json-writer-surrogates | [2228](https://github.com/RenkuOS/Source/pull/2228) | JsonTextWriter: write characters above U+FFFF as surrogate pairs | ready 2026-12-26 |
| copyengine-create-mode | [2229](https://github.com/RenkuOS/Source/pull/2229) | BCopyEngine: create files only readable by their owner | overlaps with #2096 |
| runtime-loader-link-length | [2227](https://github.com/RenkuOS/Source/pull/2227) | runtime_loader: check the length of symlinks to libraries | draft until a run on real hardware |
| intel-panel-real-refresh | [1945](https://github.com/RenkuOS/Source/pull/1945) | intel_extreme: report the refresh rate a scaling panel really runs at | user request 2026-12-23, stacked on #1930 |
| bfs-journal-ioerror | [1962](https://github.com/RenkuOS/Source/pull/1962) | bfs: fail fsync() and short log writes after a journal failure (follow-up to #1855) | after #1855 a failed journal still returned success from fsync(), a log write that stopped partway counted as written (stale blocks replayed), and "no space in log after sync" still panicked; stacked on #1855 + #1718 |
