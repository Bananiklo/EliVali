# Klangbibliothek: Herkunft und Lizenzen

**Jeder Klang des Spiels ist selbst erzeugt.** Es gibt keine fremden Aufnahmen,
keine Drittlizenz und nichts, was jemand beim Export vergessen könnte. Die
Quelle sind Rezepte in Klartext (`Data/Audio/**/*.tres`), gerechnet von
`Scripts/Core/Audio/ToneForge.gd`.

## Die vier Ordner

```
Audio/SFX/         Einmal-Klänge: bauen, blockiert, Level, Menü, Knöpfe
Audio/Buildings/   Gebäude-Stimmen und ihre Dauerschleifen, plus die Baustelle
Audio/Ambience/    das Klangbett: Wind, Vögel, Stadt
Audio/Music/       die drei Musikschichten
```

Sie werden von `Tools/GenerateAudio.gd` angelegt und gefüllt:

```
Godot --headless --script res://Tools/GenerateAudio.gd
```

## Was hier liegt (und was nicht im Repo steht)

Die `.wav`-Dateien sind **Ergebnis, nicht Quelle**, und stehen deshalb in
`.gitignore`. Das ist dieselbe Entscheidung wie beim Theme und beim Bus-Layout:
was sich aus Text erzeugen lässt, wird erzeugt und nicht eingecheckt. Konkret
spricht dafür:

- **Reproduzierbarkeit.** Jedes Rezept trägt einen festen `seed`; zwei Läufe
  ergeben Byte für Byte dieselben Dateien. Eingecheckt wäre die Datei eine
  zweite Wahrheit neben dem Rezept – und die erste, die auseinanderläuft.
- **Größe.** Die Schleifen des Klangbetts und die Musikschichten sind zusammen
  gut fünfzehn Megabyte. `.gitattributes` steht auf `* text=auto eol=lf`;
  Binärdaten sind hier Fremdkörper.
- **Das Spiel braucht sie nicht.** Ohne Dateien rechnet der `AudioDirector` die
  Klänge beim Start selbst (HT-E44). Wer das Repo frisch klont, hört dasselbe
  Spiel – nur ein paar Sekunden später die Musik.

Wer die Dateien haben will (zum Anhören, zum Nachbearbeiten oder für einen
Export ohne Synthese-Kosten), lässt das Werkzeug einmal laufen.

## Der Datei-Vorrang

`AudioDirector` sucht zu jeder Klang-id **zuerst** eine Datei:

```
res://Audio/SFX/<id>.wav        bzw. .ogg     Einmal-Klänge
res://Audio/Buildings/<id>.wav                Gebäude-Stimmen und Schleifen
res://Audio/Ambience/<id>.wav                 Klangbett
res://Audio/Music/<id>.wav                    Musikschichten
```

Gibt es sie, gewinnt sie gegen das Rezept. Ein gekaufter, aufgenommener oder von
Hand nachbearbeiteter Klang kommt also ohne eine Zeile Code-Änderung ins Spiel:
Datei ablegen, fertig. Bus, Pegel, Tonhöhen-Streuung, Hörweite und Vibration aus
der zugehörigen `.tres` gelten weiter — die Datei ersetzt den Klang, nicht seine
Rolle im Spiel.

**Achtung beim Nachbearbeiten:** eine Datei gewinnt auch gegen ein *geändertes*
Rezept. Wer ein Rezept anpasst und die Änderung nicht hört, lässt das Werkzeug
neu laufen oder löscht die Datei.

## Die Regel für fremdes Material

**Keine fremde Audiodatei ohne Eintrag in der Tabelle „Fremdes Material" unten.**
Wer eine ablegt, trägt sie vorher ein — mit Quelle, Lizenz und Datum. Eine Datei
ohne Eintrag ist ein Fehler, auch wenn sie funktioniert: bei einer
Veröffentlichung ist „ich weiß nicht mehr, woher das kam" die teuerste Antwort.

Brauchbare Lizenzen sind solche, die kommerzielle Nutzung ohne Namensnennung im
Spiel erlauben (CC0, Public Domain) oder deren Nennung im Abspann erledigt ist
(CC-BY). Alles mit „nicht kommerziell" oder „keine Bearbeitung" ist unbrauchbar
und gehört gar nicht erst ins Repo.

### Fremdes Material

| Datei | id | Quelle | Lizenz | Abgelegt am |
|---|---|---|---|---|
| _(keins)_ | | | | |

## Wie ein neuer Klang entsteht

Eine `.tres` in den passenden Ordner unter `Data/Audio/` legen, ihr eine `id` und
ein `recipe` geben, das Werkzeug laufen lassen — und die id in die Tafel in
`Scripts/Core/AudioCues.gd` eintragen, damit `Tests/AudioCoverageTest.gd` sie
kennt. Der Aufbau eines Rezepts steht in `Scripts/Core/Audio/ToneForge.gd`: jeder
Wert hat einen Namen (`notes`, `attack`, `sustain`, `lowpass`, `gain`), damit ein
Klang durch das Ändern **einer Zahl** umgestimmt werden kann.

## Erzeugte Dateien

<!-- GenerateAudio: Anfang -->

_Erzeugt von `Tools/GenerateAudio.gd` – nicht von Hand ändern._

| Datei | id | Herkunft | Länge | Art |
|---|---|---|---|---|
| `Audio/SFX/achievement.wav` | `achievement` | selbst erzeugt (Rezept `seed = 20251105`) | 0.80 s | einmalig |
| `Audio/SFX/blocked.wav` | `blocked` | selbst erzeugt (Rezept `seed = 20251105`) | 0.18 s | einmalig |
| `Audio/SFX/build_done.wav` | `build_done` | selbst erzeugt (Rezept `seed = 20251105`) | 0.26 s | einmalig |
| `Audio/SFX/build_place.wav` | `build_place` | selbst erzeugt (Rezept `seed = 20251105`) | 0.09 s | einmalig |
| `Audio/Buildings/building_default.wav` | `building_default` | selbst erzeugt (Rezept `seed = 5201`) | 0.20 s | einmalig |
| `Audio/Buildings/building_exchange.wav` | `building_exchange` | selbst erzeugt (Rezept `seed = 5210`) | 0.70 s | einmalig |
| `Audio/Buildings/building_factory.wav` | `building_factory` | selbst erzeugt (Rezept `seed = 5205`) | 0.72 s | einmalig |
| `Audio/Buildings/building_hospital.wav` | `building_hospital` | selbst erzeugt (Rezept `seed = 5206`) | 0.56 s | einmalig |
| `Audio/Buildings/building_house.wav` | `building_house` | selbst erzeugt (Rezept `seed = 5202`) | 0.36 s | einmalig |
| `Audio/Buildings/building_library.wav` | `building_library` | selbst erzeugt (Rezept `seed = 5209`) | 0.65 s | einmalig |
| `Audio/Buildings/building_office.wav` | `building_office` | selbst erzeugt (Rezept `seed = 5203`) | 0.60 s | einmalig |
| `Audio/Buildings/building_park.wav` | `building_park` | selbst erzeugt (Rezept `seed = 5208`) | 0.85 s | einmalig |
| `Audio/Buildings/building_school.wav` | `building_school` | selbst erzeugt (Rezept `seed = 5204`) | 0.90 s | einmalig |
| `Audio/Buildings/building_town_hall.wav` | `building_town_hall` | selbst erzeugt (Rezept `seed = 5207`) | 0.70 s | einmalig |
| `Audio/SFX/card_tap.wav` | `card_tap` | selbst erzeugt (Rezept `seed = 20251105`) | 0.06 s | einmalig |
| `Audio/SFX/demolish.wav` | `demolish` | selbst erzeugt (Rezept `seed = 20251105`) | 0.22 s | einmalig |
| `Audio/SFX/level_up.wav` | `level_up` | selbst erzeugt (Rezept `seed = 20251105`) | 0.90 s | einmalig |
| `Audio/SFX/menu_close.wav` | `menu_close` | selbst erzeugt (Rezept `seed = 20251105`) | 0.12 s | einmalig |
| `Audio/SFX/menu_open.wav` | `menu_open` | selbst erzeugt (Rezept `seed = 20251105`) | 0.12 s | einmalig |
| `Audio/SFX/record.wav` | `record` | selbst erzeugt (Rezept `seed = 5101`) | 0.22 s | einmalig |
| `Audio/SFX/research_done.wav` | `research_done` | selbst erzeugt (Rezept `seed = 20251105`) | 0.55 s | einmalig |
| `Audio/SFX/research_start.wav` | `research_start` | selbst erzeugt (Rezept `seed = 5102`) | 0.28 s | einmalig |
| `Audio/SFX/skill_bought.wav` | `skill_bought` | selbst erzeugt (Rezept `seed = 20251105`) | 0.24 s | einmalig |
| `Audio/SFX/ui_blip.wav` | `ui_blip` | selbst erzeugt (Rezept `seed = 5109`) | 0.05 s | einmalig |
| `Audio/SFX/ui_deselect.wav` | `ui_deselect` | selbst erzeugt (Rezept `seed = 5108`) | 0.06 s | einmalig |
| `Audio/SFX/ui_notice.wav` | `ui_notice` | selbst erzeugt (Rezept `seed = 5107`) | 0.20 s | einmalig |
| `Audio/SFX/ui_tap.wav` | `ui_tap` | selbst erzeugt (Rezept `seed = 5105`) | 0.05 s | einmalig |
| `Audio/SFX/ui_toggle.wav` | `ui_toggle` | selbst erzeugt (Rezept `seed = 5106`) | 0.04 s | einmalig |
| `Audio/SFX/upgrade_done.wav` | `upgrade_done` | selbst erzeugt (Rezept `seed = 20251105`) | 0.30 s | einmalig |
| `Audio/SFX/wonder_done.wav` | `wonder_done` | selbst erzeugt (Rezept `seed = 5104`) | 1.20 s | einmalig |
| `Audio/SFX/wonder_start.wav` | `wonder_start` | selbst erzeugt (Rezept `seed = 5103`) | 0.80 s | einmalig |
| `Audio/Music/pad.wav` | `pad` | selbst erzeugt (Rezept `seed = 1101`) | 60.00 s | Schleife |
| `Audio/Music/pulse.wav` | `pulse` | selbst erzeugt (Rezept `seed = 2202`) | 60.00 s | Schleife |
| `Audio/Music/lift.wav` | `lift` | selbst erzeugt (Rezept `seed = 3303`) | 60.00 s | Schleife |
| `Audio/Ambience/wind.wav` | `wind` | selbst erzeugt (Rezept `seed = 6101`) | 23.00 s | Schleife |
| `Audio/Ambience/birds.wav` | `birds` | selbst erzeugt (Rezept `seed = 6102`) | 29.00 s | Schleife |
| `Audio/Ambience/city.wav` | `city` | selbst erzeugt (Rezept `seed = 6103`) | 19.00 s | Schleife |
| `Audio/Buildings/loop_construction.wav` | `loop_construction` | selbst erzeugt (Rezept `seed = 6201`) | 3.20 s | Schleife |
| `Audio/Buildings/loop_exchange.wav` | `loop_exchange` | selbst erzeugt (Rezept `seed = 6210`) | 7.00 s | Schleife |
| `Audio/Buildings/loop_factory.wav` | `loop_factory` | selbst erzeugt (Rezept `seed = 6205`) | 4.00 s | Schleife |
| `Audio/Buildings/loop_hospital.wav` | `loop_hospital` | selbst erzeugt (Rezept `seed = 6206`) | 7.00 s | Schleife |
| `Audio/Buildings/loop_house.wav` | `loop_house` | selbst erzeugt (Rezept `seed = 6202`) | 9.00 s | Schleife |
| `Audio/Buildings/loop_library.wav` | `loop_library` | selbst erzeugt (Rezept `seed = 6209`) | 10.00 s | Schleife |
| `Audio/Buildings/loop_office.wav` | `loop_office` | selbst erzeugt (Rezept `seed = 6203`) | 6.00 s | Schleife |
| `Audio/Buildings/loop_park.wav` | `loop_park` | selbst erzeugt (Rezept `seed = 6208`) | 13.00 s | Schleife |
| `Audio/Buildings/loop_school.wav` | `loop_school` | selbst erzeugt (Rezept `seed = 6204`) | 11.00 s | Schleife |
| `Audio/Buildings/loop_town_hall.wav` | `loop_town_hall` | selbst erzeugt (Rezept `seed = 6207`) | 8.00 s | Schleife |
<!-- GenerateAudio: Ende -->
