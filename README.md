# Voiceover

Voiceover is a macOS app that helps you record a voiceover for a video. It plays the video,
shows each line of your script in large text when it is time to read it, and records your
microphone. Then it puts your voice on the video.

The website is at <https://kindlyops.github.io/voiceover/>.

## Features

- Shows the video and the script side by side, with the start time of each line.
- Lets you pick the microphone, and shows its level.
- Counts down for 3 seconds, then plays the video and records your voice.
- After the end of the video, records for 10 more seconds, so that you can say more. Then it
  cuts the silence at the end.
- Shows the line to read now in large text, the next line below it, and a bar for the time
  that is left for the line.
- Saves your voice as a WAV file, and the video with your voice, next to the video.
- After each take, shows the video with your voice. Then you keep the take, record another
  take, or discard the take.
- Lets you copy, share, or drag the video of the last take into another app.
- Lets you move the voice earlier or later, and save the video again.
- Reads the script from a text file or from a CSV file, and exports it as WebVTT subtitles.

## Install

Download the `.zip` file of the latest release from the
[Releases page](https://github.com/kindlyops/voiceover/releases), and follow the install steps
there. The app is signed with a Developer ID and notarized by Apple.

## Requirements

- A Mac with Apple silicon.
- macOS 14 or later.
- Xcode 16 or later, or the Command Line Tools with Swift 6.
- [just](https://github.com/casey/just), for the commands below. The commands in the
  `justfile` also work without it.

## Build and run

```sh
just run
```

The app is in `build/Voiceover.app`. When the app starts for the first time, macOS asks for
access to the microphone. Click **Allow**.

The build script signs the app with an ad-hoc signature. That signature changes with each
build, so macOS asks for microphone access again after each build. To stop this, sign with
your own certificate:

```sh
security find-identity -v -p codesigning
SIGN_IDENTITY="<name of the certificate>" just run
```

## The script

A script has one line for each part of the voiceover. Each line has a start time and the text to
read. Write the time in one of these forms:

- Seconds, for example `3.2`.
- Minutes and seconds, for example `0:03.2`.
- Hours, minutes, and seconds, for example `0:00:03.2`.

The lines must be in time order. The file must be UTF-8.

### Text files

Put the time at the start of the line, then one or more spaces or a tab, then the text. Voiceover
skips blank lines and lines that start with `#`. Use any file name extension except `.csv`, for
example `.txt` or `.tsv`.

```text
# Demo voiceover
0:00.3  This is the first line.
0:03.2  This line starts 3.2 seconds into the video.
5.9     A time in seconds also works.
```

### CSV files

Save the script from a spreadsheet as CSV, with a `.csv` file name extension.

- Put the time in the first column, and the text in the second column.
- Voiceover ignores other columns, so you can keep notes in a third column.
- If the time cell of the first row has no digits, for example `Time`, Voiceover reads that row
  as a header and skips it.
- Text with commas, quotes, or line breaks must be in double quotes, as spreadsheets write it.

```text
Time,Text,Notes
0:00.3,This is the first line.,Wide shot
0:03.2,"Then, this line.",
```

If you change the script, click **Reload** (⇧⌘R) to read it again.

## Export subtitles

Choose **File > Export Subtitles (WebVTT)…** (⇧⌘E) to save the script as a WebVTT subtitle file.
Each line shows from its start time to the start of the next line. The last line shows until the
end of the video. Lines that start after the end of the video are left out. The default file name
is the name of the video with `.vtt`, in the folder of the video, because many video players find
subtitles with that name.

## Record a take

1. Open the video and the script. Drop them on the window, or choose **File > Open** (⌘O).
2. Pick the microphone in the toolbar. Speak, and make sure that the level meter moves.
3. Click **Record** (⌘R). A 3-second countdown starts.
4. Read each line when it shows in large text. The bar shows how much of the time for the line
   is used. The next line shows below.
5. When the video ends, the recording continues for 10 seconds, so that you can say more. A
   countdown shows the time that is left. To stop the take before then, press Esc or ⌘.
   (Command-period). If you stop it during the countdown, Voiceover does not keep it.
6. When the take stops, a sheet shows the video with your voice. Press Space to play it.
7. If the voice is late or early, change **Voice timing**, then click **Save With This Timing**.
8. Pick one of these:
   - **Keep Take** (Return or Esc) keeps the files of the take and closes the sheet.
   - **Record Another Take** (⌘R) keeps this take and starts a new take.
   - **Discard Take** (⌘⌫) moves the files of the take to the Trash.

To watch the take in your default video app, click **Open in QuickTime Player** in the sheet.
The name of the button shows the name of your default app.

## Share a take

When you keep a take, the **Last take** bar under the script shows it. To share the video with
your voice, do one of these steps in the bar or in the sheet of the take:

- Click **Copy** (⇧⌘C in the bar, ⌘C in the sheet). Then paste the video into a chat, a mail, or
  a Finder folder.
- Click **Share**, and pick AirDrop, Messages, Mail, or another app.
- Drag the file icon into another app, for example a browser.

You can also open the files from the command line:

```sh
open -a build/Voiceover.app demo.mp4 demo-script.tsv
```

## The files of a take

For a video `demo.mp4` and a take at 14:22:33 on 10 December 2026, Voiceover writes these files
in the folder of the video:

| File | Contents |
| --- | --- |
| `demo-voiceover-20261210-142233.wav` | Your voice only, 24-bit, 48 kHz, mono. The first sample is at the start of the video. The file has all of the take. |
| `demo-voiceover-20261210-142233.mp4` | The video with your voice as AAC. |

The output has the same container as the video for `.mov` and `.m4v` files, and `.mp4` for all
other videos. Voiceover copies the video samples without a new encode. The output does not keep
the audio of the video.

Voiceover cuts the silence at the end of the video with your voice:

- If you do not speak after the end of the video, the output has the same length as the video.
- If you speak after the end of the video, the output ends 0.5 seconds after your last sound.
  The last frame of the video stays on the screen until the output ends.
- The output does not use the last 0.3 seconds of the take. That part can have the sound of
  the key or the click that stopped the take.

To find your last sound, Voiceover measures the level of each 50 ms of the voice. A part is
sound when it is 12 dB louder than the noise of the room. The noise is the level of the
quietest tenth of the take.

## How the sync works

Voiceover sets one host clock time as video time 0, 3 seconds after you click Record. The player
starts the video at that time with `AVPlayer.setRate(_:time:atHostTime:)`. Each microphone
buffer has the host clock time of its first sample. Voiceover writes only the audio from video
time 0, so the first sample of the WAV file is at the start of the video. If the microphone
stream has a gap of more than 5 ms, Voiceover fills it with silence, so the voice stays in sync.

## Development

| Command | What it does |
| --- | --- |
| `just build` | Builds the package. A compiler warning stops the build. |
| `just test` | Runs the tests. |
| `just lint` | Checks the format of the Swift code and the shell scripts. |
| `just format` | Formats the Swift code and the shell scripts. |
| `just app` | Builds `build/Voiceover.app`. |
| `scripts/package-release.sh <version>` | Builds the app and packs it as `dist/Voiceover-<version>.zip`. With `SIGN_IDENTITY` and `NOTARY_PROFILE`, it also notarizes the app. |
| `scripts/make-test-videos.sh` | Makes the test videos again. It needs `ffmpeg` with `libx264`. |
| `just art` | Draws the app icon and the website images with `art/scene.swift`. |

The website is the one page in `site`. When a push to `main` changes `site`, the Pages
workflow publishes it.

The code that does not need a microphone or a window is in `Sources/VoiceoverCore`, with tests
in `Tests/VoiceoverCoreTests`. The app is in `Sources/Voiceover`.

To run the checks before each commit, install the hooks with [prek](https://github.com/j178/prek):

```sh
prek install
```

## Make a release

A maintainer makes each release. The Mac that signs the app is not available to the workflows
of this repository, so a workflow in the private `kindlyops/voiceover-release` repository signs
and publishes the app.

1. Change `CFBundleShortVersionString` in `App/Info.plist` to the new version, for example
   `0.2.0`. Add 1 to `CFBundleVersion`. Merge the change.
2. Make a tag for the version on `main`, for example `v0.2.0`, and push the tag. Only a
   repository admin can make a `v` tag.
3. Start the release:

   ```sh
   gh workflow run release.yml --repo kindlyops/voiceover-release -f tag=v0.2.0
   ```

4. The workflow tests the code at the tag, and builds and signs the app. Then it notarizes the
   app with `scripts/package-release.sh`, and publishes the release with the `.zip` file and
   its checksum.

## License

MIT. See [LICENSE](LICENSE).
