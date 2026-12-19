Flush cost, 2026-12-16: laptop (Dell XPS 15 9560, x86_64, build 2419), Seagate 2 TB USB 2.5" hard disk, freshly
formatted BFS (2 KiB blocks, 8 MiB log) before every run, fsstall 50000 files, 3 runs, order changed every round.
Variants from 055e91541a (#1495): fcstock; fcraces = bfs-journal-replay-races; fcflush = bfs-log-flush-before-start;
fcboth; fcfull = first 8 commits of the fsync series (82eeddafa0). Medians (range):

| 100 folders | create s | delete s | append + fsync, median |
|---|---|---|---|
| fcstock | 42.7 (41.9-44.2) | 22.2 (21.4-23.4) | 0.4 ms |
| fcraces | 42.1 (42.0-43.4) | 22.5 (22.5-22.6) | 0.4 ms |
| fcflush | 43.5 (43.3-44.0) | 23.9 (22.8-25.1) | 0.4 ms |
| fcboth | 43.5 (41.8-44.9) | 23.9 (23.7-24.0) | 0.4 ms |
| fcfull | 42.9 (42.3-45.1) | 24.0 (23.1-24.1) | 99 ms (create + fsync file + dir: 143 ms) |

| 1 folder | create s | delete s | longest single delete s |
|---|---|---|---|
| fcstock | 33.8 (33.7-33.9) | 18.5 (18.2-19.2) | 2.8 (2.6-3.1) |
| fcboth | 36.8 (36.2-37.7) | 19.8 (19.6-20.5) | 4.4 (4.2-5.0) |
| fcfull | 36.0 (35.5-36.8) | 19.4 (19.0-20.4) | 4.5 (4.0-5.1) |

checkfs clean (0/0/0) after all 24 runs, no panic. One disk, one machine; SSD not measured. fsync runs: one per variant.
The December runs (delete 149 s in one folder) used a volume that had been in use; these started empty.
