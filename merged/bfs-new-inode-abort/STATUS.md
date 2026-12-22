
## 2026-12-18: opened

Opened as RenkuOS/Source#1656 (user OK), branch Coldfirex:bfs-new-inode-abort = 81a7ddb27d; merge-tree onto main 76688df9fd clean. Open item: put perf-scaling's quota-deadlock PR number into the soak line of the PR body (now "its PR follows"; ETA ~14:30 CST).
Soak line of #1656 now cites perf-scaling's quota-deadlock PR #1657 (95848ce585; 32-bit soak passed there). No open items.
#1495 squashed to 5995331f2d (title "bfs: restore the used block count and the groups on abort", on main 76688df9fd). Check: merge-tree of 5995331f2d + 81a7ddb27d is clean and its BFS folder is identical to the tested pair 70064ddd03 (other diffs are only main moving 1bc93cc89c -> 76688df9fd, none in BFS). #1656 text already names #1495 by that title; no edit needed.
