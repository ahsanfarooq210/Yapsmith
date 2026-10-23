# Building Reword

Needs Xcode 27 (`xcode-select -p` should print `/Applications/Xcode.app/Contents/Developer`).

```bash
./build.sh          # build/Reword.app, runs the self-tests
./build.sh dmg      # also build/Reword-<version>.dmg
open build/Reword.app
```

Checks:

```bash
.build/release/Reword --self-test
REWORD_TEST_KEY=… .build/release/Reword --live-test    # rewrites against a real AI service
REWORD_TEST_KEY=… .build/release/Reword --voice-test   # dictation with macOS voices
```

`REWORD_TEST_PROVIDER` (`gemini`, `groq`, `openRouter`) and `REWORD_TEST_MODEL` choose the service. Tests never touch the Keychain.

To release: bump `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist`, commit, then run `./release.sh`. It builds the DMG, tags, pushes and publishes the release in the public [noorxhk/reword-releases](https://github.com/noorxhk/reword-releases) repo (needs `gh auth login` once). Uploading by hand works too: attach `build/Reword-<version>.dmg` to a release there. Running copies check for it at launch and every 3 hours, post a notification and update themselves in one click (from the notification, or **Check for Updates…** in the menu bar).
