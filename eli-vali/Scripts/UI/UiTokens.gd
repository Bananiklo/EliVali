extends RefCounted
class_name UiTokens
## Zentrale Design-Tokens der Spiel-UI (HT-59, Epic HT-E18).
##
## Die **einzige Quelle der Wahrheit** für Farben, Abstände, Radien und
## Schriftgrößen. Zwei Konsumenten:
##   1. code-gebautes UI (DebugOverlay, BuildMenu, HUD …) liest die Konstanten
##      direkt (`UiTokens.COLOR_SURFACE`).
##   2. `Data/UI/MainTheme.tres` – das Default-Theme für `.tscn`-Szenen – wird
##      aus genau diesen Werten von `Tools/BuildTheme.gd` generiert. Nach einer
##      Token-Änderung also `BuildTheme.gd` neu laufen lassen, damit beide Wege
##      übereinstimmen.
##
## Style-Guide: dunkel, wenige abgestimmte Farben, viel Freiraum, klare
## Hierarchie, einheitliche Radien/Abstände, keine Emojis, Touch-Größen.
##
## Reine Konstanten-Sammlung – wird nie instanziiert.

# --- Farben ----------------------------------------------------------------
# Kernpalette: fünf Rollen (Hintergrund, Panel, erhöhtes Panel, Text,
# gedämpfter Text) plus ein Akzent für primäre Aktionen. Alles bewusst
# entsättigt und dunkel.

## App-Hintergrund hinter allen Panels (dunkelste Fläche).
const COLOR_BG: Color = Color(0.078, 0.090, 0.110)
## Standard-Panelfläche (Fenster, Leisten).
const COLOR_SURFACE: Color = Color(0.118, 0.141, 0.176)
## Leicht erhöhte Fläche für verschachtelte Elemente (Chips, Buttons, Felder).
const COLOR_SURFACE_ALT: Color = Color(0.165, 0.192, 0.235)
## Primäre Textfarbe (nahezu weiß).
const COLOR_TEXT: Color = Color(0.945, 0.957, 0.973)
## Sekundärer, zurückgenommener Text (Beschriftungen, Hinweise).
const COLOR_TEXT_MUTED: Color = Color(0.604, 0.643, 0.698)

## Akzentfarbe für die jeweils primäre Aktion eines Screens.
const COLOR_ACCENT: Color = Color(0.247, 0.710, 0.431)
## Akzent im gedrückten Zustand (dunkler).
const COLOR_ACCENT_PRESSED: Color = Color(0.196, 0.569, 0.345)
## Textfarbe auf Akzentflächen (dunkel, für Kontrast).
const COLOR_ON_ACCENT: Color = Color(0.039, 0.122, 0.075)

# Status-Farben – sparsam einsetzen, nur für echte Zustandsaussagen.
## Positiver Wert / Erfolg (deckt sich mit dem Akzent).
const COLOR_POSITIVE: Color = Color(0.247, 0.710, 0.431)
## Negativer Wert / Fehler / Abriss.
const COLOR_NEGATIVE: Color = Color(0.898, 0.325, 0.294)
## Warnung / Grenzbereich (z. B. Kapazität fast voll).
const COLOR_WARNING: Color = Color(0.878, 0.659, 0.239)

## Trennlinien und feine Rahmen.
const COLOR_BORDER: Color = Color(1.0, 1.0, 1.0, 0.08)

# --- Abstände ------------------------------------------------------------
# Eine einzige Skala. UI-Abstände immer aus dieser Liste wählen, nie krumme
# Zwischenwerte.
const SPACE_XS: int = 4
const SPACE_SM: int = 8
const SPACE_MD: int = 12
const SPACE_LG: int = 16
const SPACE_XL: int = 24
const SPACE_XXL: int = 32

# --- Radien -------------------------------------------------------------
const RADIUS_SM: int = 6
const RADIUS_MD: int = 10
const RADIUS_LG: int = 16
## Voll gerundet (Pillen-Form) – groß genug für alle vorkommenden Höhen.
const RADIUS_PILL: int = 999

# --- Schriftgrößen ----------------------------------------------------
const FONT_SM: int = 14
const FONT_MD: int = 18
const FONT_LG: int = 24
const FONT_XL: int = 32

# --- Touch & Bewegung -------------------------------------------------
## Mindest-Kantenlänge interaktiver Flächen (Finger-tauglich).
const TOUCH_MIN: int = 48
## Kurze Rückmeldung (Hover, kleine Zustandswechsel).
const ANIM_FAST: float = 0.12
## Standard-Übergang (Panels ein-/ausblenden).
const ANIM_MED: float = 0.20


## Die fünf Kernfarben in Rollen-Reihenfolge. Nur für Tests / Debug-Ausgaben.
static func core_palette() -> Array[Color]:
	return [COLOR_BG, COLOR_SURFACE, COLOR_SURFACE_ALT, COLOR_TEXT, COLOR_TEXT_MUTED]


## Die Spacing-Skala als aufsteigende Liste. Nur für Tests.
static func spacing_scale() -> Array[int]:
	return [SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL]
