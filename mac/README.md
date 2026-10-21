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

To release: bump the version in `Info.plist`, run `./build.sh dmg`, and attach the DMG to a GitHub release tagged `v<version>`. Installed apps show "Update available" in the menu.
