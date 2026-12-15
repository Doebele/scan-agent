# Scan Agent

[🇩🇪 Deutsch](README.md) · [🇬🇧 English](README.en.md) · 🇫🇷 Français

Une petite app pour la barre des menus du Mac. Elle surveille un dossier de scans et prépare les nouveaux documents pour Paperless : reconnaissance de texte, nom de fichier pertinent, fichier plus léger et classement dans le dossier cible.

![Icône de l’app](Resources/AppIcon.png)

## Captures d’écran

Toutes les données des images sont fictives.

| Menu | Nouvelles propositions de nom |
|---|---|
| <img src="docs/screenshots/fr/menu.png" width="400"> | <img src="docs/screenshots/fr/menu-suggestions.png" width="400"> |

**Réglages**

| Général | Traitement | Modèle d’IA |
|---|---|---|
| <img src="docs/screenshots/fr/settings-general.png" width="300"> | <img src="docs/screenshots/fr/settings-processing.png" width="300"> | <img src="docs/screenshots/fr/settings-ai.png" width="300"> |

## Ce que fait l’app avec chaque nouveau document

1. **Créer un PDF** : les images (JPG, PNG, TIFF, HEIC) deviennent des PDF, les PDF restent des PDF
2. **Reconnaissance de texte (OCR)** : en local avec Apple Vision (allemand, anglais, français, italien)
3. **Propositions de nom** : un modèle d’IA (local ou cloud) propose jusqu’à 3 noms, le meilleur est utilisé automatiquement
4. **Renommer** selon un modèle, par défaut `{datum}_{absender}_{art}_{thema}` (date, expéditeur, type, sujet), p. ex. `2026-12-12_Stadtwerke_Musterstadt_Rechnung_Strom_November.pdf`
5. **Compresser** avec une couche de texte invisible, pour que le PDF reste consultable par recherche
6. **Classer** dans le dossier Done. L’original part à la Corbeille. Les fichiers en erreur vont dans `Failed`.

Les PDF numériques (p. ex. reçus par e-mail) contiennent déjà du texte. Ils sont seulement renommés, pas recompressés.
Si l’IA n’est pas joignable, le fichier reste dans l’entrée et sera retraité automatiquement plus tard.

## Barre des menus

- État (en marche, traitement, en pause, erreur) et modèle d’IA actif
- Compteurs pour Entrée, Done et Failed. Un clic ouvre le dossier.
- **Liste de tous les PDF dans Done**, les plus récents en premier, avec date, taille et compression
  - 👁 ouvre le PDF
  - ✨ relit le contenu et affiche 2 à 3 nouvelles propositions de nom. Un clic sur une proposition renomme le fichier.
  - Le menu des modèles à côté permet de changer de modèle d’IA pour une nouvelle série de propositions
  - Ou saisir un nom personnalisé et cliquer sur « Renommer »
- Mettre en pause / Reprendre, « Vérifier maintenant », Réglages, Quitter

## Réglages

**Général**
- Dossiers d’entrée, Done et Failed
- Fréquence de vérification : immédiatement (nouveau fichier), toutes les 5, 10 ou 30 minutes, toutes les heures
- Supprimer l’original (Corbeille) oui/non
- Ouvrir à la connexion

**Traitement**

| Niveau | Résolution | Qualité JPEG | Remarque |
|---|---|---|---|
| Désactivée | – | – | le fichier reste inchangé, sans couche de texte |
| Légère | 200 dpi | 80 % | très lisible, fichiers plus gros |
| Moyenne | 150 dpi | 60 % | recommandé |
| Forte | 110 dpi | 45 % | petit, les petits caractères deviennent flous |
| Personnalisée | libre | libre | |

Si le PDF compressé est plus gros que l’original, l’app garde l’original.
Le modèle de nom se règle avec les variables `{datum}` (date), `{absender}` (expéditeur), `{art}` (type), `{thema}` (sujet).

**Modèle d’IA**
- **Local :** Apple Intelligence (macOS 26 ou plus, texte seulement), Ollama, LM Studio. Les modèles installés sont détectés automatiquement. Le bouton ↻ recharge la liste.
- **Cloud :** Anthropic, OpenAI, Google Gemini, OpenRouter, Mistral, DeepSeek, Grok. Chaque fournisseur a un lien pour créer une clé API. Les clés sont stockées dans le trousseau macOS et ne sont saisies qu’une fois.
- « Tester la reconnaissance d’images » vérifie si un modèle sait lire les images. Avec « Envoyer l’image de la première page », le modèle reçoit aussi une image du scan.

## Langue

L’app s’affiche en allemand, en anglais ou en français, selon la langue du système. Pour toutes les autres langues, elle est en anglais.
Les traductions se trouvent dans `Resources/<langue>.lproj/Localizable.strings`. La clé est toujours le texte allemand.

## Installer et mettre à jour

Prérequis : macOS 14 ou plus et les Xcode Command Line Tools (`xcode-select --install`). Pour Apple Intelligence : macOS 26 et Xcode 26 ou plus.

```bash
git clone https://github.com/Doebele/scan-agent.git
cd scan-agent
./scripts/build-app.sh --install
```

Le script compile l’app, la place dans `/Applications/ScanAgent.app` et la redémarre. Pour mettre à jour : `git pull` puis la même commande.
Au premier lancement, macOS demande si Scan Agent peut accéder à « Documents ». Veuillez l’autoriser.

## Dossiers par défaut

| Usage  | Dossier                      |
|--------|------------------------------|
| Entrée | `~/Documents/HP Scan`        |
| Done   | `~/Documents/HP Scan/Done`   |
| Failed | `~/Documents/HP Scan/Failed` |

## Résolution de problèmes

- **« Apple Intelligence indisponible : Le modèle est encore en cours de chargement »** : macOS télécharge encore le modèle. Vérifiez dans Réglages Système → Apple Intelligence et Siri qu’elle est activée et que les langues du Mac et de Siri correspondent. La page des réglages affiche « Prêt » dès que c’est possible.
- **« LM Studio / Ollama n’est pas joignable »** : le programme doit être lancé et (pour LM Studio) son serveur local démarré.
- **Un fichier arrive dans Failed** : la raison s’affiche en haut du menu. Vérifiez le fichier et remettez-le dans l’entrée.
- **Historique** : `~/Library/Application Support/ScanAgent/history.json`

## Structure du code

| Dossier | Contenu |
|---|---|
| `Sources/ScanAgent/App` | démarrage, surveillance du dossier et file d’attente (`AgentController`), aide aux traductions |
| `Sources/ScanAgent/Pipeline` | PDF, OCR, propositions de nom, compression, classement |
| `Sources/ScanAgent/AI` | fournisseurs d’IA, requêtes, Apple Intelligence |
| `Sources/ScanAgent/Settings` | réglages et trousseau |
| `Sources/ScanAgent/Views` | menu et fenêtre des réglages |
| `Resources` | Info.plist, icône, traductions |
| `scripts/build-app.sh` | compiler, créer l’icône, installer |

Régénérer les captures : `build/ScanAgent.app/Contents/MacOS/ScanAgent --screenshots docs/screenshots/fr -AppleLanguages "(fr)"` (idem pour `de` et `en`).
