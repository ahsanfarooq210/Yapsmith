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

To release: open a `release/x.y.z` PR that bumps `CFBundleShortVersionString` and `CFBundleVersion` in `Info.plist` and rewrites `release-notes.md`. Merging it is the release: the **Release** workflow (`.github/workflows/release.yml`) runs on every merge to main and ships only when the version is new. It builds and signs the DMG with the "Reword Dev" certificate, checks the last release would accept it as an update, tags the commit, and publishes the DMG with `release-notes.md` in the public [noorxhk/reword-releases](https://github.com/noorxhk/reword-releases) repo. `./release.sh` does the same by hand on an up-to-date main (needs `gh auth login`). Running copies check at launch and every 3 hours, post a notification and update themselves in one click.

The workflow needs three secrets in this repo: `SIGNING_CERT_P12` (the Reword Dev certificate with its private key, exported as .p12 and base64-encoded), `SIGNING_CERT_PASSWORD` (the .p12's password) and `RELEASES_TOKEN` (a fine-grained token with Contents: read and write on noorxhk/reword-releases only).
