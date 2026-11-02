Reword 0.5.3 gives the app its own name under the hood.

## What's new
- **New app ID:** Reword now runs as `io.github.noorxhk.reword`. Your settings, dictionary, rewards and saved API keys move over by themselves the first time it opens.

## Please install this one by hand
This version can't arrive through **Install update**, because the app ID changed. Install it once with the line below or the DMG. Updates work in one click again after that.

Because macOS sees a new app, it asks again for:
- **Accessibility** and **Microphone** permission (Reword's Get started tab walks you through both)
- **Open at login**, if you used it: turn it on again in Settings

## Install
Paste this in Terminal:

    curl -fsSL https://raw.githubusercontent.com/noorxhk/reword-releases/main/install.sh | bash

Or download the DMG below and drag Reword to Applications.

**Needs** macOS 26 or later on an Apple silicon Mac (M1 or newer).

Guide: https://noorxhk.github.io/reword-releases/
