#!/bin/bash
# mcwin.sh <tag>...: add files through the window (open panel path), count list items
cd ~/mct; mkdir -p run/win; cp v100.mkv a10.wav run/win/
for t in "$@"; do
	for p in $(ps | grep -E "^/boot/home/mct/bin/[M]ediaConverter" | awk '{print $(NF-3)}'); do kill -9 $p; done; sleep 1
	cp bin/MediaConverter_$t bin/MediaConverter; bin/MediaConverter > /dev/null 2>&1 & sleep 3
	(cd run/win; ~/mct/mcrefs2 -w v100.mkv a10.wav); sleep 2
	echo "$t: items after refs to the window: $(hey -o MediaConverter count Item of View MediaFileListView of Window 0)"
	hey MediaConverter quit > /dev/null 2>&1; sleep 2
done
