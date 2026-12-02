# DualSenseMac

Native macOS-App für deinen PlayStation 5 **DualSense** (und **DualSense Edge**) per USB-C (und Bluetooth) – speziell optimiert für **Mac-Gaming + Wine / Whisky / CrossOver**.

## Features

* **Custom Adaptive Triggers (L2 & R2)** – Unabhängige Effekte mit Live-10-Zonen-Vorschau und echtem Live-Druckbalken:
  * *Widerstand (Feedback)*, *Progressiv (Gas/Bremse)*, *Waffen-Druckpunkt*, *Automatik/Vibration*, *Bogen (Spannung + Snap)*, *Maschinengewehr*, *Galopp*, *Harter Anschlag (Rigid)*, *10-Zonen-Freiformkurve*
* **Live Audio-to-Haptics über USB-C (Kanäle 3 & 4)** – **Ohne BlackHole!**
  * Nutzt Apples nativen CoreAudio Process Tap (`AudioHardwareCreateProcessTap`)
  * Kann gezielt **nur dein aktives Spiel / Wine-Prozesse** abgreifen (damit Discord/Musik nicht mitvibrieren) oder das gesamte Mac-Audio
  * Echtzeit-DSP: Tiefpassfilter, Hochpassfilter, Bass-Boost (~68 Hz), Noise-Gate, Stereo-Trennung, Soft-Limiter + Resampling (44,1/48/96 kHz → 48 kHz)
  * Eingebauter **Haptik-Test (Impuls)** zum sofortigen Ausprobieren
* **Wine / Whisky-First Architektur**:
  * **Non-Exclusive HID** (`kIOHIDOptionsTypeNone`): klaut Wine, Whisky, Steam oder macOS-Spielen niemals die Button-/Stick-Eingaben
  * **Wine Keep-Alive (5 Hz / 15 Hz)**: verhindert, dass Wine/SDL2-Rumble deine Custom-Trigger überschreibt
  * **Nativer Passthrough-Modus**: pausiert Trigger-Schreiben für Spiele mit eigenem DualSense-Support (z. B. mit MacGameFix)
  * **Wine `.exe`-Erkennung**: erkennt laufende Windows-Spiele in Wine/Whisky (z. B. `Cyberpunk2077.exe`) für automatischen Profilwechsel
  * **DSX / DualSenseY UDP-Bridge (Port 6969)**: Windows-Mods von NexusMods in Wine können über `127.0.0.1:6969` direkt deine Trigger & Lightbar am Mac steuern – inkl. 1-Klick-Button für `DualSenseX_PortNumber.txt` in erkannten Whisky-Bottles!
* **Menüleiste + Dashboard**: Schließt du das Fenster, läuft DualSenseMac schlank in der Menüleiste weiter. Beim Beenden werden die Trigger automatisch zurückgesetzt.

## 🖱️ Mac-Steuerung per Controller (NEU in 2.0)

Steuere den ganzen Mac mit **DualSense oder DualShock 4** – Browser, Finder, Apps, Spiele starten.
Einmalig nötig: *Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen → DualSenseMac* erlauben.

| Taste | Drücken | Halten | L1 + Taste |
|---|---|---|---|
| Linker Stick | Maus | | |
| Rechter Stick | Scrollen | | Lautstärke |
| Touchpad | 1 Finger Maus · 2 Finger Scrollen · Klick = Linksklick (2 Finger = Rechtsklick) | | |
| ✕ | Linksklick (halten = ziehen) | | Return |
| ○ | Zurück (⌘←) | | Tab schließen |
| □ | Rechtsklick | | Neuer Tab |
| △ | Bildschirmtastatur (QWERTZ, Umlaute, Emoji) | | Neu laden |
| L1 / R1 | Tab links / rechts | | – / Vorwärts |
| L2 / R2 (analog) | Präzisions- / Turbo-Cursor | | Zoom − / + |
| ← / → | App-Umschalter (⌘⇥, ✕ bestätigt) | | Space wechseln |
| ↑ / ↓ | Mission Control / App-Exposé | | Vollbild / Minimieren |
| L3 / R3 | Spracheingabe (Whisper) / Mittelklick | | Ton aus / Play-Pause |
| Options | Spotlight | Vollbild | Mitteilungszentrale |
| Create | Escape | Bildschirmfoto-Werkzeug | Belegung einblenden |
| PS | Schreibtisch zeigen (nochmal = Fenster zurück) | Spielmodus ⇄ Desktop | Schnellmenü (mit Spiele-Hub) |
| **Create + Options** | Spielmodus ⇄ Desktop (funktioniert immer) | | |

Alles ist im Tab **Mac-Steuerung** frei belegbar (inkl. eigener Tastenkombinationen und „App öffnen“).

* **Automatischer Spielmodus**: Spiele (App-Kategorie „Spiele“, Steam-Spiele, Wine/Whisky/CrossOver, eigene Liste) schalten die Maus-Steuerung automatisch ab – der Controller gehört dann ganz dem Spiel, deine Trigger-Profile laufen weiter.
* **Spracheingabe ohne Apple-Diktat**: Mikrofon-Taste oder L3 halten und sprechen – lokal mit whisper.cpp (large-v3-turbo, ~2 s), Text wird an der Cursor-Position eingetippt. Kurz tippen = Aufnahme bis zum nächsten Druck. Voraussetzung: `brew install whisper-cpp`, Modell lädt die App auf Knopfdruck.
* **Nur in der Menüleiste**: kein Dock-Symbol, Fenster über das Menüleisten-Icon.
* **PS im Spiel = Home-Taste**: kurz drücken → raus auf den Schreibtisch mit Maus-Steuerung, nochmal → zurück ins Spiel (aktiviert das Spiel wieder, Steuerung gehört wieder dem Spiel). Im Tab einstellbar (Bildschirmfoto, Play/Pause, Diktat, Profil wechseln oder nichts).
* **Spiele-Hub**: findet installierte Spiele & Launcher und startet sie direkt im Spielmodus.
* **Schnellmenü**: Apps, Mission Control, Diktat, Medien, Bildschirmfoto, Sperren – alles per Steuerkreuz.
* **Haptisches Feedback** bei Klicks und Moduswechsel, HUD-Einblendungen, DualShock-4-Lightbar folgt dem Profil.
* **Mac per Controller entsperren** (opt-in): Passwort einmal im Tab speichern (nur macOS-Schlüsselbund), geheime Tastenfolge festlegen (Standard ↑ ↑ ↓ ↓ ✕). Am Sperrbildschirm weckt jede Taste den Bildschirm, die Folge tippt das Passwort ein – nur wenn macOS den Bildschirm wirklich als gesperrt meldet.
* Scrollen ist trackpad-artig (kontinuierlich) mit eigener Feinfühligkeits-Kurve.
* Einstellungen: `~/Library/Application Support/DualSenseMac/desktop-control.json`

## Neu bauen & installieren

```zsh
./scripts/build-app.sh
```

Die fertige App liegt in `~/Applications/DualSenseMac.app`.

## Kurze Tipps für Wine / Whisky + Steam

1. **USB-C Kabel nutzen** für Audio-to-Haptics (Kanäle 3 & 4) und niedrigste Latenz.
2. **Berechtigung beim ersten Audio-Haptik-Start:** macOS fragt einmalig nach „Systemaudioaufnahme“ – erlauben, dann läuft es dauerhaft ohne deine normalen Kopfhörer/Boxen zu verändern.
3. **Steam Input:** Wenn ein Spiel nativen DualSense-Support oder eine UDP-Mod nutzt, in Steam unter *Eigenschaften → Controller → Steam Input deaktivieren*.
4. **Profile liegen unter:** `~/Library/Application Support/DualSenseMac/profiles.json`.
