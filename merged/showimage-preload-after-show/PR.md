# Pull request description

Title: ShowImage: preload the neighbours after the image is shown

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `showimage-preload-after-show`.

When ShowImage opens an image, _LoadImage() queues it and right away also the next two and the previous image in the folder. Each is decoded by its own loader thread, so on a slow disk all four files are read at the same time, and with few CPUs the preloads also take CPU time from the image the user asked for. The requested image is still decoded first (the queue order is right), just slower. With big photos next to it, a small photo took 2.5 times as long to open from a USB hard disk (Haiku ticket #12205).

This starts the preloads when the requested image has arrived (in the kMsgImageCacheImageLoaded handler, after the image is shown) instead of with the request. Older images that arrive late and are ignored start no preloads, nor does an image that fails to load. Haiku has the same code.

## How this was tested

Dell XPS 15 9560 laptop, x86_64. ShowImage from main and from this branch (both with the same timing trace, not part of this PR), opening a 1 MB, 2 megapixel photo whose neighbours are a 48 and a 12 megapixel photo, and the same photo alone in its folder, 3 runs each, from a USB hard disk remounted before each run (empty file cache). Time until the image is drawn:

| | next to big photos | alone |
|---|---|---|
| main | 583-615 ms | 221-236 ms |
| this PR | 259-260 ms | 235-253 ms |
| this PR and the JPEGTranslator 64 KB reads PR | 147-159 ms | 116-135 ms |

Stepping through 16 photos (every third 12 MP, the others 2 MP) on a 2-CPU VM, 15 times "next", 2 rounds each, with the default number of loader threads and with 4:

| wait between steps | main | this PR |
|---|---|---|
| none | 798-839 ms total | 757-854 ms total |
| 400 ms | every step <= 18 ms | every step <= 15 ms |
| 1500 ms | every step <= 17 ms | every step <= 18 ms |

So the next image is still ready when the user looks at each image for longer than it takes to decode the next, and stepping as fast as possible is as fast as before.

Built on x86_64 and x86_gcc2. Merges cleanly with each of #1118, #1119 and #1120.

Assisted-by: Claude Opus 5.5
