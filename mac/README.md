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

`YAPSMITH_TEST_PROVIDER` (`gemini`, `groq`, `openRouter`, `openAI`, `anthropic`) and `YAPSMITH_TEST_MODEL` choose the service. Tests never touch the Keychain.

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

To release: push to main. The **Release** workflow (`.github/workflows/release.yml`) runs `release.sh`, which tests and builds the app, tags the commit and publishes the DMG as a [release in this repo](https://github.com/ahsanfarooq210/Yapsmith/releases). The version is one patch above the last tag (0.5.3 → 0.5.4); for a bigger step, set `CFBundleShortVersionString` in `Info.plist` to the version you want. The notes are the commit messages since the last tag, followed by `release-notes.md`. `./release.sh version` prints the next version, and `./release.sh` does the whole release by hand on an up-to-date main (needs `gh auth login`).

Running copies check at launch and every 3 hours, post a notification and update themselves in one click. That needs two things:

- This repo must be public: the app asks GitHub for the latest release without logging in.
- Every release must be signed with the same certificate. Add it as two repo secrets: `SIGNING_CERT_P12` (the "Yapsmith Dev" certificate with its private key, exported as .p12 and base64-encoded) and `SIGNING_CERT_PASSWORD` (the .p12's password). Without them the release is ad-hoc signed: it installs by hand, but can't update an installed copy, and macOS asks for the permissions again.
