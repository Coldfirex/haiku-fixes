## Summary

- **Zooming:** dragging far enough to the side to zoom out jumped back to the closest zoom level, as the shift overflowed. It now stops at the last level.
- **Order:** with many CPUs, a new data source could be inserted between the CPU graphs.
- **Empty range:** the position in the graph was not a number when the range of values was empty.
- **CPU speed:** CPUs with different maximum speeds used different scales in the same graph. They now share the highest one.
- **Failed sensor:** if a temperature could not be read, it was shown as 0 degrees and was mixed into the average when zoomed out. The graph now has a gap there, and the legend shows a dash.

R5OS fixed the empty range before (c1e510367110, 2026-12-13). This is a separate fix, no code was copied.

## Revert plan

Revert the commit of this pull request. Nothing else depends on it.

## How this was tested

A small test program built from the sources of the app, from `main` and with this change, ran on VMs with x86_64 (2 CPUs) and x86_gcc2h (2 CPUs, both gcc2 and the secondary x86 compiler), hrev60072+4281 (built 2026-12-25). The results were the same everywhere, apart from small differences in memory use. The branch also builds alone without warnings (`-Wall`) with all three compilers. The change was tested together with my other ActivityMonitor pull requests opened at the same time; they do not depend on each other.

| Case | Before | With this change |
|---|---|---|
| Zoom out by dragging 775 pixels | level 1 | level 128 (the last) |
| Add "Network receive" to a graph with 10 CPU entries | inserted at position 8 | after all of them |
| Position in a graph with an empty range | not a number | a valid position |
| CPUs with 3 GHz and 2 GHz | two scales | one scale, 3 GHz |
| 10 failed readings of 40, zoomed out | 4 of 10 values wrong | none wrong |
| 20 good, 20 failed, 20 good readings, drawn (x86_64 only) | line goes down to 0 and back | two lines with a gap |

Known limits: a single good reading between two failed ones is not drawn, as a line needs two points.

Not tested: a real sensor that fails now and then, and a real computer with CPUs of different speeds. These values were given to the classes of the app. The dash in the legend was not checked by eye.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
