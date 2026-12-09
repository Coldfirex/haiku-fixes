# Pull request description

Title: app_server: draw scaled bitmaps wider than 16384 pixels correctly

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `appserver-wide-scale`.

When app_server draws a bitmap scaled, the bilinear and nearest neighbor scalers keep, for every destination column, the source column as a byte offset (column * 4) in a `uint16`. That wraps around for source columns beyond 16383, so the right part of a bitmap wider than 16384 pixels was drawn from its left part, which shows as a vertical seam. ShowImage hits this with large photos, for example the reduced images of #1120 (19,006 pixels wide).

This stores the column itself and multiplies by 4 where it is used, as is already done for the rows. The limit becomes 65536 pixels, and the tables, which are on the stack, stay the same size. The 32-bit x86 SIMD routine (painter_bilinear_scale.nasm) gets the matching `shl ecx, 2`.

The offset is computed as `size_t` so that the multiplication becomes part of the address calculation. As `int` it cost a shift and a sign extension per pixel, which made bilinear scaling about 7% slower on x86_64.

## Revert plan

Revert d7227de. Nothing else depends on it.

## How this was tested

A test program draws, through an offscreen BView, a source bitmap whose pixels encode their own column, scaled down to 1000 to 1600 columns with both filters, and checks that every destination column comes from the right source column. On x86_64 (VM) and x86_gcc2 (VM, so the nasm routine is used), app_server from main and from this branch, each booted in turn:

| source width | main | this PR |
|---|---|---|
| 16000, 16384 | correct | correct |
| 16385, 20000, 21329, 60000, 65536 | wrong from column 16384 on (9 of the 10 cases; at 16385, nearest neighbor happens not to sample the last column) | correct |
| 1000 wide, 20000 high | correct | correct |

192 ordinary drawing cases (several sizes, scales, offsets and clippings, both filters) give identical pixels with main and with this PR, on both architectures.

Speed, x86_64, ms per draw (3 runs):

| | main | this PR |
|---|---|---|
| bilinear 1920x1080 -> 3000x2000 | 15.21-15.46 | 14.95-15.13 |
| bilinear 4000x3000 -> 1920x1080 | 5.65-6.44 | 5.71-5.96 |
| nearest 1920x1080 -> 3000x2000 | 2.35-2.45 | 2.34-2.52 |

On x86_gcc2 the times are within the VM's noise of main.

Assisted-by: Claude Opus 5.5
