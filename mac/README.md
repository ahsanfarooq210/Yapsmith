# Building Yapsmith

Needs Xcode 27 (`xcode-select -p` should print `/Applications/Xcode.app/Contents/Developer`).

```bash
./build.sh          # build/Yapsmith.app, runs the tests first
./build.sh dmg      # also build/Yapsmith-<version>.dmg
open build/Yapsmith.app
```

Checks:

```bash
swift test                                                 # quick, offline; add new ones in Tests/YapsmithTests
YAPSMITH_TEST_KEY=… .build/release/Yapsmith --live-test    # rewrites against a real AI service
YAPSMITH_TEST_KEY=… .build/release/Yapsmith --voice-test   # dictation with macOS voices
YAPSMITH_TEST_KEY=… .build/release/Yapsmith --speed-test speech.wav en-US   # how long the text takes after the last word (16 kHz file)
```

`YAPSMITH_TEST_PROVIDER` (`gemini`, `groq`, `openRouter`, `openAI`) and `YAPSMITH_TEST_MODEL` choose the service. Tests never touch the Keychain.

The app runs on macOS 14 and later. macOS 14 and 15 use Apple's older speech engine and have no on-device AI model; `Yapsmith.app/Contents/MacOS/Yapsmith --old-speech` does the same on a newer Mac (Dictation must be on in System Settings › Keyboard; your saved AI key isn't read). It isn't the same as running on macOS 14: check a release there too.

To work in Xcode, open `Yapsmith.xcodeproj`: ⌘R runs the app with the debugger, ⌘U runs the tests. Open the project, not `Package.swift`: run from the package, the app has no bundle and crashes at launch. The project follows the folders on disk, so new files need no setup. Releases are still built by `build.sh` from the package.

Where the code is, in `Sources/Yapsmith`:

- `main.swift`: starts the app, or a dev tool
- `App/`: app delegate and menus, navigation, updates
- `Features/`: one folder per feature, with its data, logic and views together
- `Services/AI/`: AI providers, prompts and requests
- `Services/System/`: hotkeys, clipboard, Accessibility, Keychain, login item, log
- `Design/`: colours, the font, the logo and shared views
- `Resources/Fonts/`: DM Sans and its licence (SIL Open Font License)
- `DevTools/`: live tests, dictation checks and screenshots

A new feature gets its own folder in `Features/`; code moves to `Services/` or `Design/` once several features use it.

The **Tests** workflow (`.github/workflows/tests.yml`) runs `swift test` and a release build on every pull request and every push to `staging`. It never releases anything.

The app icon and the installer's background come from `Assets/make-assets.swift`, which draws the logo with the app's own code:

```bash
cat Sources/Yapsmith/Design/{SVGPath,Mark}.swift Assets/make-assets.swift > /tmp/make-assets.swift && swift /tmp/make-assets.swift
```

To release: open a `release/x.y.z` PR that bumps `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist` and rewrites `release-notes.md`. Merging it is the release: the **Release** workflow (`.github/workflows/release.yml`) runs on every merge to main and ships only when the version is new. It builds and signs the DMG with the "Yapsmith Dev" certificate, checks the last release would accept it as an update, tags the commit, and publishes the DMG with `release-notes.md` in the public [ahsanfarooq210/yapsmith-releases](https://github.com/ahsanfarooq210/yapsmith-releases) repo. `./release.sh` does the same by hand on an up-to-date main (needs `gh auth login`). Running copies check at launch and every 3 hours, post a notification and update themselves in one click.

The workflow needs three secrets in this repo: `SIGNING_CERT_P12` (the Yapsmith Dev certificate with its private key, exported as .p12 and base64-encoded), `SIGNING_CERT_PASSWORD` (the .p12's password) and `RELEASES_TOKEN` (a fine-grained token with Contents: read and write on ahsanfarooq210/yapsmith-releases only).
