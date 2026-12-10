# Pull request description

Title: ShowImage: do not leak a BMimeType for every image shown

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `showimage-mimetype-leak`.

ShowImageWindow allocates a new BMimeType every time an image is loaded (`fMimeType = new BMimeType(...)` in the kMsgImageCacheImageLoaded handler) and never deletes the previous one, nor the last one when the window closes. The pointer is also not initialized before the first image. It is only used to fill the "Open with" menus, so it is now a BMimeType member that is set for each image; update_supporting_apps_menu() already handles an uninitialized type (GetSupportingApps() fails and the menu stays empty).

The window also never deleted its print settings (fPrintSettings, a BMessage from BPrintJob::Settings()); it now does.

Haiku has the same code.

## How this was tested

Dell XPS 15 9560 laptop, x86_64, guarded heap (`MALLOC_DEBUG=g`). ShowImage from main and from this branch: after the first image and after browsing 20 images, File > Open with lists the same applications (WebPositive for JPEG); quitting works; no debugger calls.

Built on x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
