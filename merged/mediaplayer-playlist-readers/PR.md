# Pull request description

Title: MediaPlayer: fix reading m3u and pls playlists

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaplayer-playlist-readers`.

Many ordinary playlist files don't load in MediaPlayer, or only load partly. It then shows "Nothing to Play" or an error. Cases:

- **Windows line endings.** Each entry keeps a trailing `\r`, so no file is found. A pls file's `[playlist]` header isn't recognized either.
- **Relative paths** (`song.mp3`, `../album/song.mp3`). These resolve against MediaPlayer's working directory, not the playlist's folder.
- **Non-ASCII characters in the playlist's path**, e.g. a folder named `Müsik`. The file isn't recognized as a playlist: `_IdentifyType()` compares a byte offset with a character count. `.M3U` and `.PLS` in upper case aren't recognized either.
- **A UTF-8 byte order mark**, common in `.m3u8` files written on Windows. It ends up at the start of the first entry.
- **No line ending after the last line.** The last entry is dropped.

Loading a pls file also wrote wrong durations onto the listed media files. `LengthN=` is in seconds, but it was stored as the `Media:Length` attribute, which is in microseconds. A 5-minute song then showed 0:00, and `-1` (a stream) was written too.

This PR:

- Makes `FileReadWrite::Next()` remove a `\r` before the line ending, return a last line that has no line ending, and skip a UTF-8 byte order mark.
- Resolves relative entries against the playlist's folder, and skips empty lines.
- Identifies the playlist type from the file name's extension, ignoring case.
- Trims the pls header and compares it ignoring case.
- Converts `LengthN=` to microseconds, and ignores values of 0 or less.
- Fixes two small things in `PlsReader`: it read before the start of lines beginning with `=` or a digit, and passed negative values to `isdigit()`.
- Also fixes `FileReadWrite`'s encoding conversion, which nothing uses yet. It wrote into a stack buffer the size of the input and didn't terminate it.

## Revert plan

Revert e2d2445. Nothing else depends on it.

## How this was tested

Proxmox VM, x86_64. MediaPlayer was built from main, as is and with this change. Each test playlist lists 3 copies of a system sound. After opening it, `hey MediaPlayer count PlaylistTrack of Window 0` counted the items loaded. "Error" means MediaPlayer showed "Nothing to Play" or an error alert.

| Playlist | main | this PR |
|---|---|---|
| m3u, LF line endings | 3 | 3 |
| m3u, CRLF | error | 3 |
| m3u, no line ending after the last line | 2 | 3 |
| m3u, relative entries (`a.ogg`) | error | 3 |
| m3u, `../sub/a.ogg` entries | error | 3 |
| m3u in a folder named `Müsik` | error | 3 |
| `UPPER.M3U` | error | 3 |
| `.m3u8` with byte order mark and CRLF | error | 3 |
| m3u with blank and `#EXTINF` lines | 4 | 3 |
| m3u with a 5000-character first line | 3 | 3 |
| pls, LF | 3 | 3 |
| pls, CRLF | error | 3 |
| pls with lines `=x`, `12=y`, `1=z` | 3 | 3 |

The blank-line case loaded 4 items on main: a line with only spaces became an entry for a file that doesn't exist.

For a pls with `Length1=5` and `Length2=-1`, `catattr Media:Length` on the files showed `5` and `-1` on main. With this PR it showed `5000000`, and for the second file the real duration that MediaPlayer computed itself.

The same tests were run again with MediaPlayer built for x86_gcc2 (32-bit), on a 32-bit Proxmox VM. Every case gave the same result as on x86_64. For the second file in the Length test, the computed duration was 606258 µs.

Assisted-by: Claude Opus 5.5
