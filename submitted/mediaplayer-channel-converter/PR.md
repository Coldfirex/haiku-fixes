# Pull request description

Title: MediaPlayer: fix converting between channel counts

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `mediaplayer-channel-converter`.

When you select an audio track whose channel count differs from the first track's, MediaPlayer converts it to the format the audio nodes were connected with. Examples are a film with a 5.1 soundtrack and a stereo commentary, or a mono track. `AudioChannelConverter` gets most of these conversions wrong:

- **Stereo to mono** casts the sum of both samples back to the sample type before halving it. Loud passages in integer formats wrap around: 20000 + 20000 comes out as -12768.
- **More than two channels to stereo** steps through the input by the number of *output* channels, so it mixes samples from different frames.
- **Every other combination**, e.g. stereo to 5.1, mono to 5.1 or 5.1 to mono, never writes the output buffer at all.

This PR handles any pair of channel counts:

- mono input is copied to every output channel;
- for mono output, all input channels are averaged;
- otherwise the channels both formats share are kept and the rest are silent (128 for unsigned 8-bit).

Folding center and surround into the front channels is left as a TODO.

It also checks the converter's input buffer allocation. And `AudioAdapter` no longer dereferences a NULL source when allocating one of its converters fails.

## Revert plan

Revert d808c12. Nothing else depends on it.

## How this was tested

- **Unit test.** The `convert()` template was extracted from the source before and after this change and run on fixed sample data with g++ on RenkuOS:

  | Case | main | this PR |
  |---|---|---|
  | 2->1 int16, loud | -12768, 7768 (want 20000, -25000) | correct |
  | 2->1 uint8 | 97 (want 225) | correct |
  | 1->2 float | correct | correct |
  | 6->2 float | channels 3-6 of frame 1 | front pair of each frame |
  | 2->6 int16 | output untouched | correct, silent extras |
  | 2->4 uint8 | output untouched | correct, silence 128 |
  | 6->1 int32 | output untouched | correct |
  | 1->6 int8 | output untouched | correct |

- **MediaPlayer.** On a laptop, x86_64: a file with stereo, 5.1 and mono audio tracks was played while switching tracks 1, 2, 0, 1, with main and with this PR, 2 runs each. MediaPlayer kept running and answering scripting throughout.

Both 32-bit tests were run on a 32-bit Proxmox VM. The unit test, built with gcc2 and with gcc 15 (`setarch x86`), gave the same results. MediaPlayer, built for x86_gcc2, ran the same track-switching test 2 times each with main and with this PR, and kept running every time. Neither build logged a crash.

Assisted-by: Claude Opus 5.5
