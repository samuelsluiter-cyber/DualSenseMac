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

## Neu bauen & installieren

```zsh
/Users/samuelsluiter/Projects/DualSenseMac/scripts/build-app.sh
```

Die fertige App liegt in `~/Applications/DualSenseMac.app`.

## Kurze Tipps für Wine / Whisky + Steam

1. **USB-C Kabel nutzen** für Audio-to-Haptics (Kanäle 3 & 4) und niedrigste Latenz.
2. **Berechtigung beim ersten Audio-Haptik-Start:** macOS fragt einmalig nach „Systemaudioaufnahme“ – erlauben, dann läuft es dauerhaft ohne deine normalen Kopfhörer/Boxen zu verändern.
3. **Steam Input:** Wenn ein Spiel nativen DualSense-Support oder eine UDP-Mod nutzt, in Steam unter *Eigenschaften → Controller → Steam Input deaktivieren*.
4. **Profile liegen unter:** `~/Library/Application Support/DualSenseMac/profiles.json`.
