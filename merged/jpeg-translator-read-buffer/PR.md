# Pull request description

Title: JPEGTranslator: read the input in 64 KB pieces

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `jpeg-translator-read-buffer`.

The JPEG translator reads its input 4 KB at a time (`INPUT_BUF_SIZE` in be_jdatasrc.cpp). When the file is not in the file cache, every one of those reads becomes its own disk request, which makes opening a photo slow, most of all from a USB hard disk (Haiku ticket #12205). This raises the buffer to 64 KB.

Reading a photo with an empty file cache, in pieces of the given size (BFile::Read() in a loop):

| | 4 KB | 64 KB | 1 MB |
|---|---|---|---|
| 1 MB photo, USB hard disk | 184 ms | 29 ms | 26 ms |
| 6.7 MB photo, USB hard disk | 1236 ms | 192 ms | 172 ms |
| 6.7 MB photo, NVMe | 234 ms | 2.9 ms | |

The buffer is allocated once per decompressor (`JPOOL_PERMANENT`), so this costs 60 KB more while a JPEG is decoded. The decoder may now read up to 64 KB instead of 4 KB past the end of the JPEG data; nothing uses the stream position after Translate(). Writing (be_jdatadst.cpp) is unchanged: writes go to the file cache. Haiku has the same code.

Other translators also read in small pieces (GIF byte by byte, PNG per libpng chunk). Read-ahead in the file cache would help all of them; this PR is only the JPEG part.

## How this was tested

Dell XPS 15 9560 laptop, x86_64. This translator built from main with 4 KB and with 64 KB (same flags), installed non-packaged in turn. ShowImage (main, with a timing trace that is not part of this PR) opening a 1 MB, 2 megapixel photo next to a 48 and a 12 megapixel one, and the same photo alone in its folder, 3 runs each with an empty file cache (USB disk remounted before each run; for the NVMe, 30 GB of memory touched before each run). Time until the image is drawn:

| USB hard disk | next to big photos | alone |
|---|---|---|
| 4 KB | 583-615 ms | 221-236 ms |
| 64 KB | 187-196 ms | 115-117 ms |

On the NVMe the decode of the photo (inside ShowImage) went from 57-66 ms to 28-52 ms (28-30 ms alone).

The decoded pixels are identical with both buffer sizes for 5 JPEGs: baseline 1809x2000 with EXIF, baseline 12 MP and 2 MP, progressive 12 MP, progressive 1809x2000 with restart markers.

Built on x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
