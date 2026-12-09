# Pull request description

Title: ShowImage, JPEGTranslator: open pictures too large for a BBitmap

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `showimage-large-images`.

ShowImage could not open JPEG pictures of more than about 537 megapixels: it showed "Invalid argument", and the syslog had

```
bitmap bounds is much too large: BRect(0.0, 0.0, 21720.0, 25869.0)
```

BBitmap refuses more than INT_MAX / 4 pixels (B_BAD_VALUE from BBitmap::_InitObject()), so the BBitmapStream the translator writes into cannot create the bitmap. The two pictures I tried are 21,721 × 25,870 (562 Mpx) and 24,376 × 26,955 (657 Mpx); a 12,188 × 13,478 version of the same picture opens fine.

Raising the BBitmap limit would mean bitmaps of more than 2 GiB, whose sizes and offsets are int32 in BBitmap, app_server and the translation kit. Instead ShowImage now asks the translator for a smaller image, the same way browsers and most image viewers decode large JPEGs at reduced size:

- JPEGTranslator: a caller can put `"bitmap:maxPixels"` (int64) into the ioExtension message. If the image is larger, libjpeg decodes it scaled by the largest factor M/8 that fits (scale_num/scale_denom, the same DCT scaling djpeg -scale uses), and the full size is returned in `"bitmap:fullWidth"`/`"bitmap:fullHeight"` (int32, in output orientation, after EXIF rotation). Without the field nothing changes. Private string keys like this already exist in the ioExtension message ("exif:orientation", "/progressMonitor").
- JPEGTranslator: the size of the bitmap data was computed in an int32 and overflowed for these images, so the header carried a wrong data size. It is now computed in 64 bits; if it does not fit the int32 offsets used below, the translator returns B_NO_MEMORY before writing anything.
- ShowImage asks for at most INT_MAX / 4 pixels. For a reduced image the status bar shows both sizes ("19,006 × 22,637, reduced from 21,721 × 25,870"), also after rotating; Media:Width/Media:Height get the size of the picture; and "Save as" is disabled, since it would silently save the smaller image. Both pictures open at 7/8 scale, which looks the same on screen; only zooming to 100% and more shows less detail than the file has.

Other translators ignore the field, so pictures in other formats above the limit still fail as before.

Not fixed here: app_server draws scaled bitmaps wider than 16,384 pixels wrongly (FilterInfo::index in DrawBitmapBilinear.h is a uint16), so these pictures show a vertical seam when zoomed out. Separate change.

## How this was tested

Dell XPS 15 9560 laptop, x86_64, 31 GiB; this ShowImage and JPEGTranslator (non-packaged) against the installed system. A test program decodes files through a chosen translator add-on, the way ShowImage does, and hashes the pixels.

| test | result |
|---|---|
| 3 smaller JPEGs (up to 164 Mpx), old vs new translator, with and without the field | identical pixels, no full size reported |
| 562 Mpx and 657 Mpx, without the field | old: Invalid argument (bitmap not created); new: B_NO_MEMORY before writing the header |
| 562 Mpx and 657 Mpx, with ShowImage's limit | 19,006 × 22,637 and 21,329 × 23,586 (7/8), full size reported, 7 s and 19 s |
| EXIF orientation 3, 6, 8 at full size and reduced (forced to 4/8) | reduced image rotated the same way as the full one, pixel-exact |
| limit 10,000 / negative limit | 1/8 scale / ignored |

ShowImage, scripted with hey and checked with screenshots: both pictures open; status bar and Media:Width/Height as described; "Save as" disabled for them and enabled for a normal picture; after rotating, the status bar swaps both sizes; a file with a ShowImage:orientation attribute (rotated while loading) shows the right sizes. Rotating the 657 Mpx picture twice, quitting during a rotation, and quitting and relaunching with rotations queued all worked.

Built on x86_64 and x86_gcc2 without warnings.

Assisted-by: Claude Opus 5.5
