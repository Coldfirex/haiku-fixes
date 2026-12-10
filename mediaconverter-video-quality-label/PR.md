# Pull request description

Title: MediaConverter: fix the inverted "Video quality not supported" check

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaconverter-video-quality-label` (not pushed yet).

After it creates the video track, MediaConverter calls `SetQuality()` and shows "Video quality not supported" in place of the slider label if that fails. The check was the wrong way round (`>= B_OK`), so the label changed after every conversion where the encoder accepted the quality, and stayed that way until the slider was moved. The audio track already does this check correctly.

## Revert plan

Revert e8edc0b. Nothing else depends on it.

## How this was tested

MediaConverter was driven through scripting (`hey`) on RenkuOS x86_64: add a file, choose Matroska and MPEG-4 video, set the video quality slider, convert, then read the slider label.

| Slider | main, label after converting | this PR |
|---|---|---|
| untouched (75%) | Video quality not supported | Video quality: 75% |
| 10% | Video quality not supported | Video quality: 10% |
| 50% | Video quality not supported | Video quality: 50% |
| 100% | Video quality not supported | Video quality: 100% |

The other cases of the same test run (batch, trim, cancel, multi-track file, a failing audio encoder) behaved the same as on main. 

On a 32-bit Proxmox VM, MediaConverter built for x86_gcc2 (no warnings) gave the same labels in the same test run.

Assisted-by: Claude Opus 5.5
