# Reword

A Mac menu bar app for writing faster in any app, in English, Urdu and Roman Urdu.

- **Dictate:** hold **fn**, talk, let go. The text is typed where your cursor is. Speech is turned into text on your Mac, for free and offline.
- **Rewrite:** select text and press **⌥2** for the palette (rephrase, shorten, formalize, expand, fix grammar, bullet points, summarize, 6 tones, Roman Urdu → English, English → Urdu, or your own instruction), with 3 versions to pick from. **⌥3 / ⌥4 / ⌥5** rephrase, shorten or formalize in place.
- **Voice command:** select text, hold **fn + ⌃** and say what to change. With nothing selected, your question opens in Perplexity.
- **Snippets, dictionary, per-app styles:** say "my calendar" to type your booking link, teach it names, and make WhatsApp get casual Roman Urdu while Mail gets professional English.

Rewriting uses **your own free AI key** (Google Gemini, Groq, OpenRouter, or any OpenAI-compatible service). Reword has no server and no account. Everything stays on your Mac.

---

## Install (for friends and family)

Needs **macOS 26 (Tahoe) or later** on an **Apple silicon Mac** (M1 or newer).

1. Download `Reword-<version>.dmg` from the [releases page](https://github.com/noorxhk/reword/releases) and open it.
2. Drag **Reword** into **Applications**, then open it from Applications.
3. macOS says it can't check the app, because it isn't notarized yet. Open **System Settings › Privacy & Security**, scroll down and click **Open Anyway** next to Reword. You only do this once.
4. Allow the two permissions it asks for:
   - **Accessibility**, so hotkeys can read and replace the selected text.
   - **Microphone**, the first time you hold fn.
5. **Free up the fn key:** System Settings › Keyboard › "Press 🌐 key to" › **Do Nothing**. Otherwise fn opens the emoji picker.
6. Pick your language in **Settings › Voice › I speak**: English, English (India), Urdu or Hindi. Urdu speech comes out as Roman Urdu.

Dictation works now. For rewriting, add a free key:

### Get a free AI key (about a minute)

In Reword, open **Settings › AI**, pick a service and click **Get a free key**:

| Service | Good for | Where |
|---|---|---|
| **Google Gemini** (default) | Best with Urdu | [aistudio.google.com/apikey](https://aistudio.google.com/apikey), sign in with Google, then **Create API key** |
| **Groq** | Fastest replies | [console.groq.com/keys](https://console.groq.com/keys), then **Create API Key** |
| **OpenRouter** | Many free models (Gemma, DeepSeek…) | [openrouter.ai/keys](https://openrouter.ai/keys), then **Create Key** |
| **Other** | Any OpenAI-compatible API | Paste its base URL and key |

Paste the key and click **Test key**. Reword picks a good model for that key, and you can change it with **Choose**. The key is saved in your Mac's Keychain and only ever sent to that service.

Free keys have limits set by each service, and they change over time. If you hit one, Reword tells you. Switch service or try again later. Note that Gemini's free tier may use your prompts to improve Google's models.

## Using it

| Do this | To |
|---|---|
| Hold **fn**, talk, let go | Dictate into any app |
| Double-tap **fn**, talk, tap fn | Dictate hands-free |
| Select text, hold **fn + ⌃**, talk | Voice command on the selection (or ask Perplexity) |
| **Esc** while listening | Cancel |
| Select text, **⌥2** | Palette: actions, tones, languages, 3 versions, refine |
| Select text, **⌥3 / ⌥4 / ⌥5** | Rephrase / shorten / formalize in place |
| **⌘Z** in the app | Undo a rewrite |

Change any hotkey in **Settings › Hotkeys**. Open the main window from the menu bar icon › **Open Reword** to see your stats, history, dictionary, snippets and app styles.

**What needs a key:** rewriting, voice commands on selected text, and the smart part of dictation cleanup (self-corrections like "2pm, actually 3pm", spoken lists, other tones and scripts). Without a key, dictation still removes "um"/"uh", turns "new line", "comma", "full stop" and "question mark" into formatting, and for English uses Apple's on-device model.

## Privacy

- Speech is recognized on your Mac (Apple SpeechAnalyzer). Audio never leaves it.
- Text you rewrite goes from your Mac straight to the AI service you chose, with your key. There's no Reword server in between.
- History, snippets, dictionary and settings live on your Mac (`~/Library/Application Support/Reword/history.json` and the app's preferences). Your key lives in the Keychain. **History › Clear history** deletes it.

---

## How it works

```
Your Mac
├─ Reword.app (Swift)
│  ├─ fn / hotkeys ─▶ Accessibility: copy the selection, paste the result, restore the clipboard
│  ├─ Speech ─▶ Apple SpeechAnalyzer (on-device; English, Urdu, Hindi)
│  ├─ Cleanup ─▶ instant local rules, AI only when needed
│  └─ Keychain (key) · UserDefaults (settings) · history.json
└──────── HTTPS with your key ────────▶ Gemini / Groq / OpenRouter
```

| Part | Tech |
|---|---|
| App | Swift 6.4, SwiftUI + AppKit, Swift Package Manager, macOS 26+ |
| Dictation | Speech framework (SpeechAnalyzer / SpeechTranscriber), AVAudioEngine |
| On-device AI | Foundation Models (English cleanup when there's no key or the service fails) |
| Cloud AI | OpenAI-compatible `chat/completions`, called directly from the app |
| Hotkeys | Carbon `RegisterEventHotKey`; fn via `NSEvent` monitors |
| Storage | Keychain, UserDefaults, one JSON file. No database, no server. |
| Updates | The app checks this repo's latest GitHub release and shows "Update available" in the menu |

### Project layout

```
mac/                      the app
  Sources/Reword/
    main.swift            app start, menu bar, Settings, key prompt, self-tests
    Palette.swift         ⌥2 palette and quick actions
    Rewriter.swift        actions, prompts, providers, AI calls, settings
    Voice.swift           fn key, recording, speech recognition, dictation cleanup
    Library.swift         snippets, dictionary, app styles, focused-field reader, login item, updates
    Home.swift            main window: home, history, stats
    LibraryViews.swift    dictionary, snippets and app styles screens
    System.swift          hotkeys, copy/paste bridge, the floating pill
    LiveTest.swift        --live-test
    VoiceTest.swift       --voice-test
  build.sh                builds build/Reword.app (and the DMG)
  Info.plist
backend/                  optional Express server from the earlier "free plan" design; the app no longer uses it
frontend/                 unrelated React starter
```

## Build from source

Needs **Xcode 27** (`xcode-select -p` should print `/Applications/Xcode.app/Contents/Developer`).

```bash
cd mac
./build.sh            # builds build/Reword.app and runs the self-tests
open build/Reword.app
./build.sh dmg        # also builds build/Reword-<version>.dmg
```

**Keep Accessibility across rebuilds (one time).** Each ad-hoc-signed build looks like a new app to macOS, so you'd have to remove and re-add Reword in Accessibility every time. To avoid that:
1. Keychain Access › Certificate Assistant › Create a Certificate…
2. Name `Reword Dev`, Identity Type **Self Signed Root**, Certificate Type **Code Signing** › Create.
3. Run `./build.sh` again (it prints `Signed with: Reword Dev`), then re-add Reword in Accessibility one last time.

### Checks

```bash
cd mac
.build/release/Reword --self-test                                 # parsing, snippets, cleanup rules, hotkeys (also run by build.sh)
REWORD_TEST_KEY=sk-or-… .build/release/Reword --live-test         # every rewrite action and error message against a real service
REWORD_TEST_KEY=sk-or-… .build/release/Reword --voice-test        # dictation end to end with macOS voices (English, Urdu, Hindi)
.build/release/Reword --snapshot /tmp/shots                       # render every screen to PNG
.build/release/Reword --transcribe file.aiff ur-IN WhatsApp       # what dictation hears and types for an audio file
```

`REWORD_TEST_PROVIDER` (`gemini`, `groq`, `openRouter`) and `REWORD_TEST_MODEL` pick another service. The tests never read or write your Keychain.

## Releasing a new version

1. Bump `CFBundleShortVersionString` (e.g. `0.3.0`) and `CFBundleVersion` in `mac/Info.plist`.
2. `cd mac && ./build.sh dmg`
3. On GitHub, create a release in `noorxhk/reword` tagged `v0.3.0` and attach `build/Reword-0.3.0.dmg`.

Installed copies see "Update available" in the menu bar menu the next time they start.

**Before sharing beyond friends:** get an Apple Developer ID ($99/year), sign with it, and notarize (`xcrun notarytool`), so people don't need "Open Anyway" and the Accessibility permission survives updates.

## Troubleshooting

| Problem | Fix |
|---|---|
| ⌥2 / fn does nothing | Settings › Permission must be green. If it isn't, or you just updated, remove Reword in Privacy & Security › Accessibility and add it again. |
| fn opens emoji picker | System Settings › Keyboard › "Press 🌐 key to" › Do Nothing |
| Urdu comes out as English nonsense | Settings › Voice › I speak › Urdu. The pill shows the language while listening. |
| "…needs a free AI key" | Settings › AI: add a key and click Test key |
| "free … limit is used up" | That service's free limit. Wait, or pick another service in Settings › AI. |
| "didn't accept the key" | Copy the key again from the service's page; check you picked the matching service |
| A name keeps coming out wrong | Add it in Dictionary |
