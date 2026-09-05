# Audiodateien und ihre Lizenzen

**Zurzeit liegt hier keine einzige Audiodatei — und das ist der Normalzustand.**

Alle Klänge und Musikschichten des Spiels entstehen zur Laufzeit aus
`Scripts/Core/Audio/ToneForge.gd`. Es gibt keine fremden Aufnahmen, keine
Drittlizenz und nichts, was jemand beim Export vergessen könnte. Die Rezepte
stehen als Text in `Data/Audio/SFX/*.tres` und `Data/Audio/Music/*.tres`.

Diese Datei existiert trotzdem, weil sie den **Ort** markiert, an dem die Regel
steht — und weil Git leere Ordner nicht speichert.

## Der Datei-Vorrang

`AudioDirector` sucht zu jeder Klang-id **zuerst** eine Datei:

```
res://Audio/SFX/<id>.wav      bzw. .ogg
res://Audio/Music/<id>.wav    bzw. .ogg
```

Gibt es sie, gewinnt sie gegen das Rezept. Ein gekaufter oder aufgenommener
Klangsatz kommt also ohne eine Zeile Code-Änderung ins Spiel: Datei ablegen,
fertig. Bus, Pegel, Tonhöhen-Streuung und Vibration aus der zugehörigen `.tres`
gelten weiter — die Datei ersetzt den Klang, nicht seine Rolle im Spiel.

## Die Regel

**Keine Audiodatei ohne Eintrag in der Tabelle unten.** Wer eine Datei hier
ablegt, trägt sie vorher ein — mit Quelle, Lizenz und Datum. Eine Datei ohne
Eintrag ist ein Fehler, auch wenn sie funktioniert: bei einer Veröffentlichung
ist „ich weiß nicht mehr, woher das kam" die teuerste Antwort.

Brauchbare Lizenzen sind solche, die kommerzielle Nutzung ohne Namensnennung im
Spiel erlauben (CC0, Public Domain) oder deren Nennung im Abspann erledigt ist
(CC-BY). Alles mit „nicht kommerziell" oder „keine Bearbeitung" ist unbrauchbar
und gehört gar nicht erst ins Repo.

| Datei | id | Quelle | Lizenz | Aufgenommen am |
|---|---|---|---|---|
| _(keine)_ | | | | |

## Warum überhaupt selbst rechnen?

- **Lizenzlage.** Eigenerzeugung, Punkt. Keine Recherche, kein Abspann, kein
  Risiko bei einer Veröffentlichung.
- **Kein Binärballast.** `.gitattributes` steht auf `* text=auto eol=lf`; WAVs
  und OGGs sind hier Fremdkörper, und ihre `.import`-Dateien wären es auch.
- **Nahtlose Schleifen.** Bei selbst gerechneter Musik lässt sich der
  Schleifenstoß mathematisch schließen (ganze Zyklen je Schleife plus
  eingekreuzter Schwanz) statt in einem Editor „gut genug" geschnitten.
- **Prüfbarkeit.** `Tests/AudioTest.gd` misst Rahmenzahl, Format, Spitzenpegel
  und die Sprunghöhe am Schleifenstoß. Bei einer fremden Datei ginge davon
  nichts.

Der Preis ist ehrlich: es klingt nach Synthesizer, nicht nach Orchester. Genau
dafür gibt es den Datei-Vorrang.
