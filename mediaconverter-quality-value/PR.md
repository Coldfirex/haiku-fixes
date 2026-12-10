# Pull request description

Title: MediaConverter: use the quality slider values

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaconverter-quality-value` (not pushed yet).

The audio and video quality slider handlers stored `value / 100.0` cast to an integer, which is 0 for 1–99 and 1 for 100. `_UpdateLabels()` did the same to the initial 75 when the window was built. `_ConvertFile()` then passed `quality / 100.0` to `SetQuality()`, so the encoder got 0.0 or 0.01.

The ffmpeg encoder treats 0.0 as "use the default" (1.0), so every slider position gave the highest quality, except 100%, which set the bitrate to 1% of the normal one: the slider worked backwards at its top end and did nothing elsewhere.

The handlers now store the slider value itself, and updating the labels leaves the stored values alone.

## Revert plan

Revert a3b598a. Nothing else depends on it.

## How this was tested

MediaConverter was driven through scripting (`hey`) on RenkuOS x86_64. A 20-second 320x240 H.264 file was converted to Matroska and MPEG-4 video at each video quality setting. The table shows the output size in bytes:

| Video quality | 1% | 5% | 10% | 20% | 30% | 50% | 75% | 100% |
|---|---|---|---|---|---|---|---|---|
| main | 852471 | 852471 | 852471 | 852471 | 852471 | 852471 | 852471 | 182393 |
| this PR | 182393 | 375697 | 605195 | 849127 | 852471 | 852471 | 852471 | 852471 |

From 30% up, the size stays the same: at this small picture size, the encoder's bitrate is high enough that it already uses its finest quantizer. With a 4-second 320x240 file, 10% gave 118121 bytes against 315068 on main, and 100% gave 315068 against 73896 on main.

The audio slider uses the same code path. It could not be tested end to end, because audio encoding fails with every encoder on this RenkuOS version, on main too (see the MediaConverter audit notes).

On 32-bit (x86_gcc2), 10% gave 118071 bytes against 320686 on main, and 100% gave 320686 against 74050 on main.

Assisted-by: Claude Opus 5.5
