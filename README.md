# Scan Agent

Kleine Mac-App für die Menüleiste. Sie überwacht einen Scan-Ordner und erledigt für jedes neue Dokument:

1. **PDF**: Bilder (JPG, PNG, TIFF, HEIC) werden zu PDF, PDFs bleiben PDF
2. **OCR**: Texterkennung lokal mit Apple Vision (Deutsch, Englisch, Französisch, Italienisch)
3. **Namensvorschläge**: ein KI-Modell (lokal oder Cloud) macht bis zu 3 Vorschläge, der beste wird genommen
4. **Umbenennen** nach Schema, Standard `{datum}_{absender}_{art}_{thema}`, z. B. `2026-09-24_UBS_Switzerland_AG_Kündigung_Restrukturierung.pdf`
5. **Komprimieren** (Aus / Leicht / Mittel / Stark / Eigene) mit unsichtbarer Textebene, damit das PDF durchsuchbar bleibt
6. **Ablegen** im Done-Ordner. Das Original wandert in den Papierkorb. Fehlerhafte Dateien kommen nach `Failed`.

Digitale PDFs (z. B. aus E-Mails) haben schon Text: Sie werden nur umbenannt, nicht neu komprimiert.
Ist die KI nicht erreichbar, bleibt die Datei im Eingang und wird später erneut versucht.

## KI-Modelle

- **Lokal:** Apple Intelligence (ab macOS 26, nur Text), Ollama, LM Studio (Modelle werden automatisch erkannt, Knopf zum Aktualisieren)
- **Cloud:** Anthropic, OpenAI, Google Gemini, OpenRouter, Mistral, DeepSeek, Grok
- API-Keys liegen im macOS-Schlüsselbund. Neben jedem Anbieter gibt es einen Link zum Erstellen des Keys.
- „Bilderkennung testen“ prüft, ob ein Modell Bilder lesen kann.

## Installieren

Voraussetzung: macOS 14 oder neuer und die Xcode Command Line Tools (`xcode-select --install`).

```bash
./scripts/build-app.sh --install
```

Beim ersten Start fragt macOS, ob Scan Agent auf „Dokumente“ zugreifen darf. Bitte erlauben.

## Standard-Ordner

| Zweck   | Ordner                          |
|---------|---------------------------------|
| Eingang | `~/Documents/HP Scan`           |
| Fertig  | `~/Documents/HP Scan/Done`      |
| Fehler  | `~/Documents/HP Scan/Failed`    |

Alle Ordner lassen sich in den Einstellungen ändern.
