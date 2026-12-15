# Scan Agent

[🇩🇪 Deutsch](README.md) · 🇬🇧 English · [🇫🇷 Français](README.fr.md)

A small macOS menu bar app. It watches a scan folder and prepares new scans for Paperless: text recognition, a meaningful file name, a smaller file, and filing into the target folder.

![App icon](Resources/AppIcon.png)

## Screenshots

All data in the images is made up.

| Menu | New name suggestions |
|---|---|
| <img src="docs/screenshots/en/menu.png" width="400"> | <img src="docs/screenshots/en/menu-suggestions.png" width="400"> |

**Settings**

| General | Processing | AI Model |
|---|---|---|
| <img src="docs/screenshots/en/settings-general.png" width="300"> | <img src="docs/screenshots/en/settings-processing.png" width="300"> | <img src="docs/screenshots/en/settings-ai.png" width="300"> |

## What the app does with every new document

1. **Create PDF**: images (JPG, PNG, TIFF, HEIC) become PDFs, PDFs stay PDFs
2. **Text recognition (OCR)**: locally with Apple Vision (German, English, French, Italian)
3. **Name suggestions**: an AI model (local or cloud) proposes up to 3 names, the best one is used automatically
4. **Rename** using a pattern, default `{datum}_{absender}_{art}_{thema}` (date, sender, type, subject), e.g. `2026-12-12_Stadtwerke_Musterstadt_Rechnung_Strom_November.pdf`
5. **Compress** with an invisible text layer so the PDF stays searchable
6. **File** into the Done folder. The original goes to the Trash. Files that fail go to `Failed`.

Digital PDFs (e.g. from e-mails) already contain text. They are only renamed, not recompressed.
If the AI is not reachable, the file stays in the inbox and is retried automatically later.

## Menu bar

- Status (running, processing, paused, error) and the active AI model
- Counters for Inbox, Done and Failed. A click opens the folder.
- **List of all PDFs in Done**, newest first, with date, size and compression
  - 👁 opens the PDF
  - ✨ re-reads the content and shows 2 to 3 new name suggestions. Clicking one renames the file.
  - The model menu next to it switches the AI model for a new round of suggestions
  - Or type your own name and click “Rename”
- Pause / Resume, “Check now”, Settings, Quit

## Settings

**General**
- Folders for Inbox, Done and Failed
- Check interval: immediately (on new file), every 5, 10 or 30 minutes, hourly
- Delete original (Trash) on/off
- Launch at login

**Processing**

| Level | Resolution | JPEG quality | Note |
|---|---|---|---|
| Off | – | – | file stays unchanged, no text layer |
| Light | 200 dpi | 80 % | very readable, larger files |
| Medium | 150 dpi | 60 % | recommended |
| Strong | 110 dpi | 45 % | small, fine print gets blurry |
| Custom | free | free | |

If the compressed PDF is larger than the original, the app keeps the original.
The file name pattern is configurable with the placeholders `{datum}` (date), `{absender}` (sender), `{art}` (type), `{thema}` (subject).

**AI model**
- **Local:** Apple Intelligence (macOS 26 or later, text only), Ollama, LM Studio. Installed models are detected automatically. The ↻ button reloads the list.
- **Cloud:** Anthropic, OpenAI, Google Gemini, OpenRouter, Mistral, DeepSeek, Grok. Each provider has a link to create an API key. Keys are stored in the macOS Keychain and only need to be entered once.
- “Test image recognition” checks whether a model can read images. With “Send image of first page” the model also gets an image of the scan.

## Language

The app appears in German, English or French, matching the Mac’s system language. For all other languages it uses English.
Translations live in `Resources/<language>.lproj/Localizable.strings`. Each key is the German text.

## Install and update

Requirements: macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`). For Apple Intelligence: macOS 26 and Xcode 26 or later.

```bash
git clone https://github.com/Doebele/scan-agent.git
cd scan-agent
./scripts/build-app.sh --install
```

The script builds the app, puts it into `/Applications/ScanAgent.app` and restarts it. To update, run `git pull` and the same command.
On first launch macOS asks whether Scan Agent may access “Documents”. Please allow it.

## Default folders

| Purpose | Folder                       |
|---------|------------------------------|
| Inbox   | `~/Documents/HP Scan`        |
| Done    | `~/Documents/HP Scan/Done`   |
| Failed  | `~/Documents/HP Scan/Failed` |

## Troubleshooting

- **“Apple Intelligence not available: The model is still loading”**: macOS is still downloading the model. Check under System Settings → Apple Intelligence & Siri that it is turned on and that the Mac and Siri languages match. The settings page shows “Ready” as soon as it works.
- **“LM Studio / Ollama is not reachable”**: the program must be running and (for LM Studio) its local server must be started.
- **A file ends up in Failed**: the reason is shown at the top of the menu. Check the file and put it back into the inbox.
- **History**: `~/Library/Application Support/ScanAgent/history.json`

## Code structure

| Folder | Content |
|---|---|
| `Sources/ScanAgent/App` | app start, folder watching and queue (`AgentController`), translations helper |
| `Sources/ScanAgent/Pipeline` | PDF, OCR, name suggestions, compression, filing |
| `Sources/ScanAgent/AI` | AI providers, requests, Apple Intelligence |
| `Sources/ScanAgent/Settings` | settings and Keychain |
| `Sources/ScanAgent/Views` | menu and settings window |
| `Resources` | Info.plist, app icon, translations |
| `scripts/build-app.sh` | build, create icon, install |

Regenerate screenshots: `build/ScanAgent.app/Contents/MacOS/ScanAgent --screenshots docs/screenshots/en -AppleLanguages "(en)"` (same for `de` and `fr`).
