extends RefCounted
class_name UiTokens
## Zentrale Design-Tokens der Spiel-UI (HT-59, Epic HT-E18).
##
## Die **einzige Quelle der Wahrheit** für Farben, Abstände, Radien und
## Schriftgrößen. Zwei Konsumenten:
##   1. code-gebautes UI (DebugOverlay, BuildCatalogUI, HUD …) liest die Konstanten
##      direkt (`UiTokens.COLOR_SURFACE`).
##   2. `Data/UI/MainTheme.tres` – das Default-Theme für `.tscn`-Szenen – wird
##      aus genau diesen Werten von `Tools/BuildTheme.gd` generiert. Nach einer
##      Token-Änderung also `BuildTheme.gd` neu laufen lassen, damit beide Wege
##      übereinstimmen.
##
## Style-Guide seit dem UI-Rework: **iOS-Look**. Keine Menübänder, keine Kästen
## um Kästen – die Bedienelemente schweben einzeln über der Welt. Was trägt, ist
## eine milchige, dunkle Glasfläche mit Haarlinie und weichem Schatten; darauf
## steht weißer Text in der System-Schrift des Geräts. Farbe kommt nur dort vor,
## wo sie eine Aussage hat (Akzent, Warnung, Fehler), Bewegung nur als kurzes
## Ein-/Ausblenden.
##
## Reine Konstanten-Sammlung – wird nie instanziiert.

# --- Farben ----------------------------------------------------------------
# Kernpalette: fünf Rollen (Hintergrund, Panel, erhöhtes Panel, Text,
# gedämpfter Text) plus ein Akzent für primäre Aktionen. Die Werte folgen der
# dunklen iOS-Systempalette: fast schwarze Flächen, reinweißer Text, ein
# einziger kräftiger Akzent.

## App-Hintergrund hinter allen Panels (dunkelste Fläche).
const COLOR_BG: Color = Color(0.043, 0.047, 0.055)
## Standard-Panelfläche (Sheets, Dialoge).
const COLOR_SURFACE: Color = Color(0.110, 0.118, 0.133)
## Leicht erhöhte Fläche für verschachtelte Elemente (Chips, Buttons, Felder).
const COLOR_SURFACE_ALT: Color = Color(0.169, 0.180, 0.200)
## Primäre Textfarbe (iOS „label" – reines Weiß).
const COLOR_TEXT: Color = Color(1.0, 1.0, 1.0)
## Sekundärer, zurückgenommener Text (Beschriftungen, Hinweise).
const COLOR_TEXT_MUTED: Color = Color(0.639, 0.651, 0.686)

## Akzentfarbe für die jeweils primäre Aktion eines Screens (iOS-Grün).
const COLOR_ACCENT: Color = Color(0.196, 0.843, 0.294)
## Akzent im gedrückten Zustand (dunkler).
const COLOR_ACCENT_PRESSED: Color = Color(0.145, 0.671, 0.231)
## Textfarbe auf Akzentflächen (dunkel, für Kontrast).
const COLOR_ON_ACCENT: Color = Color(0.031, 0.086, 0.043)

# Status-Farben – sparsam einsetzen, nur für echte Zustandsaussagen.
## Positiver Wert / Erfolg (deckt sich mit dem Akzent).
const COLOR_POSITIVE: Color = Color(0.196, 0.843, 0.294)
## Negativer Wert / Fehler / Abriss (iOS-Rot).
const COLOR_NEGATIVE: Color = Color(1.0, 0.271, 0.227)
## Warnung / Grenzbereich, z. B. Kapazität fast voll (iOS-Orange).
const COLOR_WARNING: Color = Color(1.0, 0.624, 0.039)

## Trennlinien und feine Rahmen.
const COLOR_BORDER: Color = Color(1.0, 1.0, 1.0, 0.10)

# --- Ast-Farben des Skill-Baums (HT-160) ------------------------------------
# Vier Äste plus Bau sahen bisher alle gleich aus - eine graue Kartenmenge, in
# der man den eigenen Weg nicht wiederfindet. Jeder Ast bekommt deshalb eine
# eigene Farbe aus der iOS-Systempalette; sie taucht am Reiter, am Kartenrand
# und an der Kante auf, damit Zugehörigkeit ohne Lesen erkennbar ist.
#
# Die Zuordnung steht hier und nicht im Skill-Tree-Code: Farbe ist ein Token,
# kein Bildschirm-Detail. Welche Äste es gibt, sagen weiterhin die Daten
# (`SkillData.branch`) - ein Ast ohne Eintrag bekommt `COLOR_TEXT_MUTED`.
const COLOR_BRANCH_KNOWLEDGE: Color = Color(0.039, 0.518, 1.0)
const COLOR_BRANCH_ECONOMY: Color = Color(1.0, 0.800, 0.039)
const COLOR_BRANCH_POPULATION: Color = Color(0.188, 0.820, 0.847)
const COLOR_BRANCH_STATE: Color = Color(0.686, 0.322, 0.871)
const COLOR_BRANCH_BUILD: Color = Color(1.0, 0.584, 0.0)

## Ast-Schlüssel (`SkillData.branch`) -> Farbe.
const COLOR_BRANCH: Dictionary = {
	&"knowledge": COLOR_BRANCH_KNOWLEDGE,
	&"economy": COLOR_BRANCH_ECONOMY,
	&"population": COLOR_BRANCH_POPULATION,
	&"state": COLOR_BRANCH_STATE,
	&"build": COLOR_BRANCH_BUILD,
}

# --- Glas ------------------------------------------------------------------
# Alles, was frei über der 3D-Welt schwebt (HUD-Chips, Icon-Buttons,
# Bau-Karten, Benachrichtigungen), steht auf einer dieser beiden Flächen statt
# auf einem deckenden Panel. Sie sind absichtlich dunkel und durchscheinend:
# der Staat darunter bleibt sichtbar, der weiße Text bleibt trotzdem lesbar.

## Grundfläche eines schwebenden Bedienelements.
const COLOR_GLASS: Color = Color(0.055, 0.063, 0.078, 0.52)
## Dieselbe Fläche im Hover-/Aktiv-Zustand bzw. für längere Texte.
const COLOR_GLASS_STRONG: Color = Color(0.055, 0.063, 0.078, 0.74)
## Haarlinie am oberen Rand einer Glasfläche – die Kante, die sie vom
## Hintergrund abhebt, ohne einen Rahmen zu zeichnen.
const COLOR_HAIRLINE: Color = Color(1.0, 1.0, 1.0, 0.14)

## Weicher Schlagschatten unter schwebenden Flächen. Er ersetzt das frühere
## Menüband: die Elemente heben sich davon ab, ohne dass eine Leiste sie
## zusammenfassen müsste.
const COLOR_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.38)
## Weichzeichnungsradius und Versatz des Schattens.
const SHADOW_SIZE: int = 14
const SHADOW_OFFSET: Vector2 = Vector2(0, 5)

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
# Deutlich runder als vorher: auf dem Handy ist die runde Ecke das, was ein
# Element als antippbar ausweist.
const RADIUS_SM: int = 8
const RADIUS_MD: int = 14
const RADIUS_LG: int = 22
## Sheets und Modals – die größte Rundung im Spiel.
const RADIUS_XL: int = 30
## Voll gerundet (Pillen-Form) – groß genug für alle vorkommenden Höhen.
const RADIUS_PILL: int = 999

# --- Schriften ----------------------------------------------------------
## Schrift-Kandidaten in Reihenfolge: die UI übernimmt die System-Schrift des
## Geräts (iOS/macOS: SF Pro, Windows: Segoe UI, Android: Roboto). Genau das
## macht den „Handy-Look" aus – die UI sieht aus wie das Betriebssystem, auf dem
## sie läuft. Findet sich keine davon, fällt Godot auf seine eigene Schrift
## zurück.
const FONT_FAMILY: PackedStringArray = [
	"SF Pro Text", "SF Pro Display", "Helvetica Neue",
	"Segoe UI Variable Text", "Segoe UI", "Roboto", "Noto Sans", "sans-serif",
]

## Schriftschnitte: normaler Fließtext und der halbfette Schnitt für Titel,
## Zahlen und Buttons. Der Wechsel zwischen beiden trägt die Hierarchie – nicht
## Farbe, nicht Großbuchstaben.
const FONT_WEIGHT_REGULAR: int = 400
const FONT_WEIGHT_SEMIBOLD: int = 600

# --- Schriftgrößen ----------------------------------------------------
## Kleinste Größe der Skala. Nur für Beschriftungen auf sehr schmalen Flächen,
## wo `FONT_SM` nicht mehr passt – etwa die Bau-Karten in der Baukatalog-
## Schublade (HT-E48), von denen zwei nebeneinander in eine Spalte von einem
## Zehntel Bildschirmbreite gehen.
const FONT_XS: int = 12
const FONT_SM: int = 15
const FONT_MD: int = 17
const FONT_LG: int = 24
const FONT_XL: int = 34

# --- Touch & Bewegung -------------------------------------------------
## Mindest-Kantenlänge interaktiver Flächen (Finger-tauglich).
const TOUCH_MIN: int = 48
## Kurze Rückmeldung (Hover, kleine Zustandswechsel).
const ANIM_FAST: float = 0.12
## Standard-Übergang (Panels ein-/ausblenden).
const ANIM_MED: float = 0.20


## Farbe eines Skill-Baum-Astes (HT-160). Ein Ast ohne eigene Farbe bekommt die
## gedämpfte Textfarbe - er verschwindet dadurch nicht, hebt sich nur nicht ab.
static func branch_color(branch: StringName) -> Color:
	return COLOR_BRANCH.get(branch, COLOR_TEXT_MUTED)


## Die fünf Kernfarben in Rollen-Reihenfolge. Nur für Tests / Debug-Ausgaben.
static func core_palette() -> Array[Color]:
	return [COLOR_BG, COLOR_SURFACE, COLOR_SURFACE_ALT, COLOR_TEXT, COLOR_TEXT_MUTED]


## Die Spacing-Skala als aufsteigende Liste. Nur für Tests.
static func spacing_scale() -> Array[int]:
	return [SPACE_XS, SPACE_SM, SPACE_MD, SPACE_LG, SPACE_XL, SPACE_XXL]


## Die System-Schrift in einem der beiden Schnitte. Sowohl der Theme-Generator
## (`Tools/BuildTheme.gd`) als auch code-gebautes UI holen ihre Schrift hier, damit
## nirgends eine abweichende Familie auftaucht.
static func system_font(weight: int = FONT_WEIGHT_REGULAR) -> SystemFont:
	var font := SystemFont.new()
	font.font_names = FONT_FAMILY
	font.font_weight = weight
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font.allow_system_fallback = true
	return font
