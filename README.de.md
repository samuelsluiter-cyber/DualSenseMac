# DualSenseMac

Native macOS-App für deinen PlayStation-Controller (**DualSense**, **DualSense Edge** und **DualShock 4**) per USB-C oder Bluetooth – für **komplette Mac-Steuerung** sowie **Mac-Gaming + Wine / Whisky / CrossOver**.

## Mac-Steuerung per Controller

Steuere den ganzen Mac per Controller – Browser, Finder, Apps, Spracheingabe, Makros und Spiele.
Einmalig nötig: *Systemeinstellungen → Datenschutz & Sicherheit → Bedienungshilfen → DualSenseMac* erlauben.

### Standardbelegung

Die Belegung ist unter **Mac-Steuerung → Belegung** frei anpassbar (inkl. eigener Tastenkombinationen, „App öffnen“ und Makros). **L1 gedrückt halten** öffnet die zweite Ebene.

| Taste | Drücken | Halten | L1 + Taste |
|---|---|---|---|
| **Linker Stick** | Maus | – | – |
| **Rechter Stick** | Scrollen | – | Lautstärke |
| **Touchpad** | 1 Finger Maus · 2 Finger Scrollen | – | – |
| **Touchpad-Klick** | Linksklick (2 Finger = Rechtsklick) | – | Rechtsklick |
| **✕ Kreuz** | Linksklick (halten = ziehen) | – | Return ↩ |
| **○ Kreis** | Zurück (`⌘←`) | – | Tab schließen (`⌘W`) |
| **□ Quadrat** | Rechtsklick | – | Neuer Tab (`⌘T`) |
| **△ Dreieck** | Bildschirmtastatur (QWERTZ, Umlaute, Emoji) | – | Neu laden (`⌘R`) |
| **L1** | Vorheriger Tab (`⌃⇧⇥`) | Ebenen-Taste (`L1 + Taste`) | – |
| **R1** | Nächster Tab (`⌃⇥`) | – | Tab (`⇥`) |
| **L2** | Scrollen ↑ (analog, Druck = Tempo) | – | Zoom − (`⌘−`) |
| **R2** | Scrollen ↓ (analog, Druck = Tempo) | – | Zoom + (`⌘+`) |
| **← / →** | App-Umschalter ← / → (`⌘⇧⇥` / `⌘⇥`, `✕` bestätigt) | – | Space links / rechts (`⌃←` / `⌃→`) |
| **↑ / ↓** | Mission Control / App-Exposé | – | Vollbild (`⌃⌘F`) / Minimieren (`⌘M`) |
| **L3** | Spracheingabe (Whisper, lokal) | – | Ton aus/an |
| **R3** | Radial-Menü (bleibt offen) | Mittelklick (Link in neuem Tab) | Play / Pause |
| **Options** | Spotlight (`⌘␣`) | Vollbild an/aus (`⌃⌘F`) | Mitteilungszentrale |
| **Create / Share** | Escape ⎋ | Bildschirmfoto-Werkzeug (`⌘⇧5`) | Belegung einblenden |
| **PS** | Schreibtisch zeigen | Spielmodus ⇄ Desktopmodus | Schnellmenü |
| **Mikrofon-Taste (DualSense)** | Spracheingabe (Whisper, lokal) | – | Play / Pause |
| **Create + Options** | Spielmodus ⇄ Desktopmodus (funktioniert immer) | – | – |

### Kern-Features der Mac-Steuerung

* **Analoges L2/R2-Scrollen & sanftes Scrollen**: L2 (hoch) und R2 (runter) scrollen stufenlos per Druckstärke – sanft zum Lesen, voll gedrückt zum schnellen Durchblättern (trackpad-artig über eigenen 120-Hz-Scroll-Thread). Beide gleichzeitig drücken = **Enter**; **L1 + R1** = **Tab**. Optional lassen sich auch Präzisions- und Turbo-Cursor zuweisen.
* **Radial-Menü (Kreismenü)**: **R3 drücken** öffnet mittig ein 8-teiliges Kreismenü, das offen bleibt: mit dem **rechten Stick** zeigst du auf ein Segment (haptisches Feedback beim Wechsel), **✕** oder nochmal **R3** führt es aus, **○** schließt. Hältst du die Taste, führt Stick + Loslassen sofort aus. Alle 8 Slots inkl. Makros und eigener Labels sind unter **Mac-Steuerung → Belegung** mit Live-Vorschau anpassbar.
* **Lokale Spracheingabe (Whisper) inkl. Schnellmodus**:
  * **Mikrofon-Taste (DualSense)** oder **L3**: halten = Push-to-Talk (ab 0,4 s loslassen beendet die Aufnahme), kurz tippen = Aufnahme starten/stoppen.
  * Läuft komplett lokal über `whisper.cpp` (kein Apple-Diktat, keine Cloud); Mikrofon frei wählbar, automatische Pegel-Normalisierung, Stille-/Rauschfilter und Halluzinationsfilter. Der Text wird direkt an der Cursor-Position eingefügt.
  * **Schnellmodus (`whisper-server`)**: hält das Modell über einen lokalen Server (`127.0.0.1`) im Arbeitsspeicher (~1 GB RAM) für schnelle Transkription, beendet sich nach 10 Min. Pause automatisch und fällt bei Bedarf auf `whisper-cli` zurück.
  * Voraussetzung: `brew install whisper-cpp`. Ein passendes ggml-Modell (z. B. `large-v3-turbo`) lässt sich direkt unter **Mac-Steuerung → Sprache** herunterladen oder auswählen.
* **Sprachbefehle** (optional, greifen nur, wenn der gesamte Satz ein Befehl ist – alles andere wird normal getippt):
  * *Browser & Fenster*: „neuer Tab“, „Tab schließen“, „Tab wiederherstellen“, „nächster Tab“, „vorheriger Tab“, „zurück“, „vorwärts“, „neu laden“, „Adressleiste“, „neues Fenster“, „Fenster schließen“, „Vollbild“, „minimieren“, „Schreibtisch“, „Mission Control“, „App beenden“
  * *Bearbeiten & Tasten*: „kopieren“, „einfügen“, „ausschneiden“, „rückgängig“, „wiederholen“, „alles markieren“, „speichern“, „suchen“, „Enter“ / „absenden“, „Escape“ / „abbrechen“, „Zoom rein“ / „Zoom raus“
  * *Medien & System*: „lauter“, „leiser“, „stumm“ / „Ton aus“, „Pause“ / „Play“, „nächster Titel“, „vorheriger Titel“, „heller“, „dunkler“, „Bildschirmfoto“ / „Screenshot“, „Spotlight“, „Bildschirm sperren“, „Tastatur“, „Spiele“
  * *Apps, Web & Suche*: „öffne \<App/Webseite\>“ (z. B. „öffne Spotify“, „öffne YouTube“, „öffne spiegel punkt de“), „suche nach \<Begriff\>“ / „google \<Begriff\>“
  * *Makros*: „Makro \<Name\>“ oder der eigene Sprachbefehl eines Makros
* **Makros mit Aufnahme**:
  * Eigene Abfolgen aus Tastenkombinationen, Text, Pausen, Apps, Webseiten und Controller-Aktionen (inkl. Vorlagen und Verschachtelung).
  * **Live-Aufnahme** zeichnet Tastatureingaben (auch Controller-Shortcuts) und App-Wechsel direkt als Schritte auf.
  * Startbar per Controller-Taste, per Sprache oder über „Test (3 s)“; erneutes Drücken bricht ein laufendes Makro ab.
* **Profile pro App**:
  * Eigene Tasten-Overrides je App (z. B. Vorlagen für Spotify, VLC, IINA oder beliebige installierte Apps); nicht geänderte Tasten nutzen weiter deine globale Belegung.
  * Das aktive Profil wechselt automatisch mit der Vordergrund-App und wird im Belegungs-Overlay (`L1 + Create`) angezeigt.
* **Automatischer Spielmodus & Spiele-Hub**:
  * Erkannte Spiele (App-Kategorie „Spiele“, Steam, Wine/Whisky/CrossOver, eigene Liste) schalten automatisch in den Spielmodus – der Controller gehört dann ganz dem Spiel, Trigger-Profile laufen weiter.
  * **PS kurz im Spiel** (Standard: Home): wechselt auf den Schreibtisch mit Maus-Steuerung und mit einem weiteren Druck direkt zurück ins Spiel (frei konfigurierbar).
  * **Spiele-Hub** & **Schnellmenü** (`L1 + PS`): Apps, Spiele und Systemfunktionen direkt per Steuerkreuz.
* **Mac per Controller entsperren** (Opt-in):
  * Anmeldepasswort wird ausschließlich im macOS-Schlüsselbund gespeichert (nie im Klartext).
  * Geheime Tastenfolge (mind. 4 Tasten, max. 2 s Pause zwischen den Tasten; Standard: `↑ ↑ ↓ ↓ ✕`).
  * Am Sperrbildschirm weckt jede Taste das Display; das Passwort wird nur eingegeben, solange macOS den Bildschirm aktiv als gesperrt meldet.
* **Energiesparen**:
  * Adaptiver Polling-Timer: 120 Hz nur bei aktiver Desktop-Steuerung; nach 1 s Ruhe taktet die App automatisch herunter (20 Hz Desktop-Idle, 10 Hz Spielmodus-Idle, 2 Hz aus, 0,5 Hz ohne Controller) und wacht bei jeder Eingabe sofort wieder auf.
  * HID-Telemetrie-Filter drosselt Analog-Updates im Leerlauf, lässt PS-/Mute-Flanken aber sofort durch; Wine-Scanner und `whisper-server` pausieren bzw. beenden sich im Leerlauf selbstständig.
* **Mehrsprachige Oberfläche (English, Deutsch, Français)**: Erkennt die macOS-Systemsprache automatisch und lässt sich jederzeit live ohne Neustart über das Globus-Symbol in der Symbolleiste, die Menüleiste oder unter **Allgemein → Sprache** umschalten. Integrierte Sprachbefehle funktionieren ebenfalls auf Deutsch, Englisch und Französisch.
* **Schlank in der Menüleiste**: Kein Dock-Symbol (`LSUIElement`), Fenster jederzeit über das Menüleisten-Icon erreichbar. Haptisches Feedback und HUD-Einblendungen optional abschaltbar.

## Adaptive Trigger, Audio-Haptik & Wine / Whisky

* **Custom Adaptive Triggers (L2 & R2)** – unabhängige Effekte mit Live-10-Zonen-Vorschau und Live-Druckbalken:
  * *Widerstand (Feedback)*, *Progressiv (Gas/Bremse)*, *Waffen-Druckpunkt*, *Automatik/Vibration*, *Bogen (Spannung + Snap)*, *Maschinengewehr*, *Galopp*, *Harter Anschlag (Rigid)*, *10-Zonen-Freiformkurve*
* **Live Audio-to-Haptics über USB-C (Kanäle 3 & 4)** – ohne BlackHole:
  * Nutzt Apples CoreAudio Process Tap (`AudioHardwareCreateProcessTap`) gezielt für aktive Spiele/Wine-Prozesse oder das gesamte Mac-Audio.
  * Echtzeit-DSP: Tiefpass-/Hochpassfilter, Bass-Boost (~68 Hz), Noise-Gate, Stereo-Trennung, Soft-Limiter + Resampling (44,1/48/96 kHz → 48 kHz) inkl. Haptik-Test.
* **Wine / Whisky / CrossOver**:
  * **Non-Exclusive HID** (`kIOHIDOptionsTypeNone`): klaut Spielen keine Eingaben.
  * **Wine Keep-Alive (5 Hz / 15 Hz)** und **Nativer Passthrough** für Spiele mit eigenem DualSense-Support.
  * **Wine-`.exe`-Erkennung** für automatischen Profilwechsel.
  * **DSX / DualSenseY UDP-Bridge (Port 6969)**: Windows-Mods steuern über `127.0.0.1:6969` Trigger & Lightbar am Mac – inkl. 1-Klick-Button für `DualSenseX_PortNumber.txt` in erkannten Whisky-/CrossOver-Bottles.

## Neu bauen & installieren

```zsh
./scripts/build-app.sh
```

Die fertige App liegt unter `~/Applications/DualSenseMac.app`.

* Einstellungen Mac-Steuerung: `~/Library/Application Support/DualSenseMac/desktop-control.json`
* Trigger- & Haptik-Profile: `~/Library/Application Support/DualSenseMac/profiles.json`

## Kurze Tipps für Wine / Whisky + Steam

1. **USB-C-Kabel nutzen** für Audio-to-Haptics (Kanäle 3 & 4) und niedrigste Latenz.
2. **Berechtigung beim ersten Audio-Haptik-Start:** macOS fragt einmalig nach „Systemaudioaufnahme“ – erlauben, deine normalen Kopfhörer/Boxen bleiben unverändert.

## Unterstützen

DualSenseMac ist kostenlos und Open Source. Wenn dir die App weiterhilft, kannst du die Weiterentwicklung (und eine Apple Developer ID für notarisierte Builds) über [**GitHub Sponsors**](https://github.com/sponsors/samuelsluiter-cyber) unterstützen.
3. **Steam Input:** Wenn ein Spiel nativen DualSense-Support oder eine UDP-Mod nutzt, in Steam unter *Eigenschaften → Controller → Steam Input deaktivieren*.

---

## Lizenz & Hinweis

MIT-Lizenz – siehe [LICENSE](LICENSE). Entwickelt von [Samuel Sluiter](https://samuelsluiter-cyber.github.io/) ([`@samuelsluiter-cyber`](https://github.com/samuelsluiter-cyber)).

*DualSense, DualShock und PlayStation sind Marken von Sony Interactive Entertainment Inc. Mac und macOS sind Marken von Apple Inc. DualSenseMac ist ein unabhängiges, inoffizielles Open-Source-Projekt und steht in keiner Verbindung zu Sony oder Apple.*
