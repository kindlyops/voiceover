## Install

Voiceover needs a Mac with Apple silicon and macOS 14 or later.

1. Download the `.zip` file below, and open it.
2. Move `Voiceover.app` to the Applications folder.
3. Open Voiceover. macOS does not open it, because Apple did not notarize this build.
4. Open System Settings > Privacy & Security. Find the message about Voiceover, and click
   **Open Anyway**.
5. When Voiceover asks for access to the microphone, click **Allow**.

To check the download, compare its checksum with the `.sha256` file:

```sh
shasum -a 256 Voiceover-*.zip
```

See the [README](https://github.com/statik/voiceover#readme) for how to record a take.
