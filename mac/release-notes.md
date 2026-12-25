Reword is now Yapsmith.

## What's new
- **New name:** the app, its menu and its windows all say Yapsmith. It does everything Reword did.
- **New app ID:** it runs as `io.github.ahsanfarooq210.yapsmith`. Your Reword settings, dictionary, history and saved API keys are copied over the first time it opens. If macOS won't hand over a saved key, paste it again in Settings › AI.

## Coming from Reword
Yapsmith is a separate app, so Reword can't update itself to it. Install it once with the line below or the DMG, then quit and delete Reword: with both running, each would type your dictation.

Because macOS sees a new app, it asks again for:
- **Accessibility** and **Microphone** permission (Yapsmith's Get started tab walks you through both)
- **Open at login**, if you used it: turn it on again in Settings

## Install
Paste this in Terminal:

    curl -fsSL https://raw.githubusercontent.com/ahsanfarooq210/yapsmith-releases/main/install.sh | bash

Or download the DMG below and drag Yapsmith to Applications.

**Needs** macOS 14 or later on an Apple silicon Mac (M1 or newer).

On macOS 14 and 15, turn on Dictation in System Settings › Keyboard first: Yapsmith uses its speech engine there. Urdu and Work offline need macOS 26.

Guide: https://ahsanfarooq210.github.io/yapsmith-releases/
