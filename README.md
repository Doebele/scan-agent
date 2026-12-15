# Scan Agent

🇩🇪 Deutsch · [🇬🇧 English](README.en.md) · [🇫🇷 Français](README.fr.md)

Kleine Mac-App für die Menüleiste. Sie überwacht einen Scan-Ordner und bereitet neue Scans für Paperless vor: Texterkennung, sinnvoller Dateiname, kleinere Datei, Ablage im Zielordner.

![App-Icon](Resources/AppIcon.png)

## Screenshots

Alle Daten in den Bildern sind erfunden.

| Menü | Neue Namensvorschläge |
|---|---|
| <img src="docs/screenshots/de/menu.png" width="400"> | <img src="docs/screenshots/de/menu-suggestions.png" width="400"> |

**Einstellungen**

| Allgemein | Verarbeitung | KI-Modell |
|---|---|---|
| <img src="docs/screenshots/de/settings-general.png" width="300"> | <img src="docs/screenshots/de/settings-processing.png" width="300"> | <img src="docs/screenshots/de/settings-ai.png" width="300"> |

## Was die App mit jedem neuen Dokument macht

1. **PDF erstellen**: Bilder (JPG, PNG, TIFF, HEIC) werden zu PDF, PDFs bleiben PDF
2. **Texterkennung (OCR)**: lokal mit Apple Vision (Deutsch, Englisch, Französisch, Italienisch)
3. **Namensvorschläge**: ein KI-Modell (lokal oder Cloud) macht bis zu 3 Vorschläge, der beste wird automatisch genommen
4. **Umbenennen** nach Schema, Standard `{datum}_{absender}_{art}_{thema}`, z. B. `2026-12-12_Stadtwerke_Musterstadt_Rechnung_Strom_November.pdf`
5. **Komprimieren** mit unsichtbarer Textebene, damit das PDF durchsuchbar bleibt
6. **Ablegen** im Done-Ordner. Das Original wandert in den Papierkorb. Fehlerhafte Dateien kommen nach `Failed`.

Digitale PDFs (z. B. aus E-Mails) haben schon Text. Sie werden nur umbenannt, nicht neu komprimiert.
Ist die KI nicht erreichbar, bleibt die Datei im Eingang und wird später automatisch erneut versucht.

## Menüleiste

- Status (läuft, verarbeitet, pausiert, Fehler) und das aktive KI-Modell
- Zähler für Eingang, Done und Failed. Ein Klick öffnet den Ordner.
- **Liste aller PDFs in Done**, die neuesten zuerst, mit Datum, Größe und Komprimierung
  - 👁 öffnet das PDF
  - ✨ liest den Inhalt neu und zeigt 2 bis 3 neue Namensvorschläge. Ein Klick auf einen Vorschlag benennt die Datei um.
  - Im Modell-Menü daneben wechselst du das KI-Modell für eine neue Runde Vorschläge
  - Alternativ einen eigenen Namen eintippen und „Umbenennen“ klicken
- Pausieren / Fortsetzen, „Jetzt prüfen“, Einstellungen, Beenden

## Einstellungen

**Allgemein**
- Ordner für Eingang, Done und Failed
- Prüfintervall: Sofort (bei neuer Datei), 5, 10 oder 30 Minuten, stündlich
- Original löschen (Papierkorb) ein/aus
- Beim Anmelden starten

**Verarbeitung**

| Stufe | Auflösung | JPEG-Qualität | Hinweis |
|---|---|---|---|
| Aus | – | – | Datei bleibt unverändert, ohne Textebene |
| Leicht | 200 dpi | 80 % | sehr gut lesbar, größere Dateien |
| Mittel | 150 dpi | 60 % | empfohlen |
| Stark | 110 dpi | 45 % | klein, Kleingedrucktes wird unscharf |
| Eigene | frei | frei | |

Wird das komprimierte PDF größer als das Original, behält die App das Original.
Das Namensschema ist frei wählbar mit den Platzhaltern `{datum}`, `{absender}`, `{art}`, `{thema}`.

**KI-Modell**
- **Lokal:** Apple Intelligence (ab macOS 26, nur Text), Ollama, LM Studio. Installierte Modelle werden automatisch erkannt. Der Knopf ↻ lädt die Liste neu.
- **Cloud:** Anthropic, OpenAI, Google Gemini, OpenRouter, Mistral, DeepSeek, Grok. Neben jedem Anbieter gibt es einen Link zum Erstellen des API-Keys. Keys liegen im macOS-Schlüsselbund und werden nur einmal eingegeben.
- „Bilderkennung testen“ prüft, ob ein Modell Bilder lesen kann. Mit „Bild der ersten Seite mitsenden“ bekommt das Modell zusätzlich ein Bild des Scans.

## Sprache

Die App erscheint auf Deutsch, Englisch oder Französisch, passend zur Systemsprache des Mac. Bei allen anderen Sprachen ist sie auf Englisch.
Die Übersetzungen liegen in `Resources/<sprache>.lproj/Localizable.strings`. Der Schlüssel ist jeweils der deutsche Text.

## Installieren und aktualisieren

Voraussetzung: macOS 14 oder neuer und die Xcode Command Line Tools (`xcode-select --install`). Für Apple Intelligence: macOS 26 und Xcode 26 oder neuer.

```bash
git clone https://github.com/Doebele/scan-agent.git
cd scan-agent
./scripts/build-app.sh --install
```

Das Skript baut die App, legt sie nach `/Applications/ScanAgent.app` und startet sie neu. Für ein Update genügt `git pull` und derselbe Befehl.
Beim ersten Start fragt macOS, ob Scan Agent auf „Dokumente“ zugreifen darf. Bitte erlauben.

## Standard-Ordner

| Zweck   | Ordner                       |
|---------|------------------------------|
| Eingang | `~/Documents/HP Scan`        |
| Fertig  | `~/Documents/HP Scan/Done`   |
| Fehler  | `~/Documents/HP Scan/Failed` |

## Probleme lösen

- **„Apple Intelligence nicht verfügbar: Das Modell wird noch geladen“**: macOS lädt das Modell noch herunter. Prüfe unter Systemeinstellungen → Apple Intelligence & Siri, ob sie eingeschaltet ist und ob Mac- und Siri-Sprache zusammenpassen. Die Einstellungsseite meldet „Bereit“, sobald es geht.
- **„LM Studio / Ollama ist nicht erreichbar“**: Das Programm muss laufen und (bei LM Studio) der lokale Server gestartet sein.
- **Datei landet in Failed**: Der Grund steht oben im Menü. Datei prüfen und wieder in den Eingang legen.
- **Verlauf**: `~/Library/Application Support/ScanAgent/history.json`

## Aufbau des Codes

| Ordner | Inhalt |
|---|---|
| `Sources/ScanAgent/App` | Start der App, Ordnerüberwachung und Warteschlange (`AgentController`) |
| `Sources/ScanAgent/Pipeline` | PDF, OCR, Namensvorschläge, Komprimierung, Ablage |
| `Sources/ScanAgent/AI` | KI-Anbieter, Aufrufe, Apple Intelligence |
| `Sources/ScanAgent/Settings` | Einstellungen und Schlüsselbund |
| `Sources/ScanAgent/Views` | Menü und Einstellungsfenster |
| `scripts/build-app.sh` | Bauen, Icon erzeugen, installieren |

Screenshots neu erzeugen: `build/ScanAgent.app/Contents/MacOS/ScanAgent --screenshots docs/screenshots/de -AppleLanguages "(de)"` (für `en` und `fr` entsprechend).
