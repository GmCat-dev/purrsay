# Purrsay by GmCat

**Talk and it types.** Purrsay is a free voice-to-text app for your computer. You talk, it writes your words
into a text box with proper punctuation and without the "um"s, you fix anything you like, then copy it anywhere.
It can read your words back to you, too.

Everything runs on your own computer: your voice never leaves it. After a one-time download of the listening
and voice files, Purrsay works without the internet.

Website and downloads: **https://purrsay.gmcat.io** · Windows, Mac, Linux and Android now; iPhone is on the way.

## What it does

- **Tap to talk** (or Ctrl+Space). Words go where your cursor is.
- **Tidy-up**: Exact (word for word), Clean (punctuation, no ums or repeats) or Polished (small grammar fixes too).
  Tidy-up runs on your computer (a small language model), or with Claude if you have Claude Code installed and
  signed in. "Exact words" puts back exactly what you said.
- **Live words**: see your words while you talk; each sentence is tidied at the pause.
- **Play** reads back the last part, everything, or what you select.
- Spell check, saved notes, copy all, 10 color themes with day and night, 7 GmCat icons (her mouth opens while
  you record), your own words list (names it should know, or fixes like `Jim Cat -> GmCat`).

## How it works

- `app/server.mjs`: a small Node.js helper on 127.0.0.1 only. It refuses requests from any other web page.
- Listening: [whisper.cpp](https://github.com/ggml-org/whisper.cpp) with the `small.en` model (and `base.en` for
  live words). Tidy-up on your computer: [llama.cpp](https://github.com/ggml-org/llama.cpp) with
  Qwen2.5-1.5B-Instruct. Read-back: [Piper](https://github.com/rhasspy/piper) with the public-domain voices
  Kristin and Bryce.
- `app/models.json`: the files downloaded on first run, pinned to exact versions on Hugging Face and checked
  against their SHA-256 fingerprints before use.
- `purrsay` (Linux) and `build/windows/launcher.c` (Windows, `Purrsay.exe`): the launcher. It starts the helper and opens
  Purrsay as an app window: Microsoft Edge on Windows; Brave, Chrome, Chromium, Edge or Vivaldi on Linux (its own small
  profile, never your main browser profile), or your normal browser.

## Build it yourself

`build/package-linux.sh`, `build/package-windows.sh` (with `build/windows/purrsay.iss`, Inno Setup) and
`build/package-mac.sh` build the downloads; `android/` is the Android app (whisper.cpp on the phone via
`android/build-native.sh`, the same page served by a small helper inside the app, Android's own voices for read-back) from this code (see `build/versions.env` for the exact versions
of everything it uses). GitHub Actions runs it for every release, checks the results on clean machines (`build/smoke.sh`, `build/smoke-windows.ps1`, `build/smoke-mac.sh`), and
records a signed build attestation, so you can check a download came from this code:

    gh attestation verify Purrsay-Windows-setup.exe --repo GmCat-dev/purrsay

or compare its SHA-256 with `SHA256SUMS.txt` in the release (or at https://apps.gmcat.io/verify/).

## Licence

Purrsay's code is free under the [GNU AGPL-3.0](LICENSE). A [commercial licence](COMMERCIAL.md) is available if you
want to use it without the AGPL's terms. The GmCat name, character and artwork are not covered by either licence.
Third-party parts and their licences: [NOTICE.md](NOTICE.md). Security reports: [SECURITY.md](SECURITY.md).
