extends Resource
class_name DayPhaseData
## Eine Stützstelle der Tageszeit (HT-183 – Präsentation, Säule "Bevölkerung"
## als Bild).
##
## Der Lichtwechsel ist **keine Formel**, sondern eine Tabelle: für ein paar
## Zeitpunkte am Tag steht hier ausgeschrieben, wie der Staat aussehen soll –
## Sonnenstand, Lichtfarbe, Umgebungslicht, Himmel. Zwischen zwei Stützstellen
## blendet der `DayCycle` weich über. Wer den Abend wärmer oder die Nacht heller
## haben will, ändert genau eine Zahl in genau einer Datei und muss dafür nichts
## nachrechnen.
##
## Die Werte sind rein optisch: keine Regel, keine Rate, kein Kennwert hängt an
## der Tageszeit.

## Zeitpunkt im Tag als Anteil (0.0 = Mitternacht, 0.5 = Mittag). Die Reihenfolge
## der Stützstellen ergibt sich aus diesem Wert, nicht aus dem Dateinamen.
@export_range(0.0, 1.0, 0.001) var time_of_day: float = 0.0

## Name der Phase – nur zur Orientierung im Inspector und in Meldungen.
@export var display_name: String = ""

## Höhe der Sonne über dem Horizont in Grad. Unter etwa 5° steht sie so flach,
## dass die Schatten quer über den ganzen Staat laufen.
@export_range(-10.0, 90.0, 0.5) var sun_elevation_deg: float = 45.0

## Himmelsrichtung der Sonne in Grad. Sie wandert über den Tag, damit die
## Schatten die Seite wechseln und derselbe Staat am Abend anders aussieht.
@export_range(0.0, 360.0, 0.5) var sun_azimuth_deg: float = 150.0

## Farbe des gerichteten Lichts.
@export var light_color: Color = Color(1.0, 1.0, 1.0)

## Stärke des gerichteten Lichts.
@export_range(0.0, 4.0, 0.01) var light_energy: float = 1.0

## Farbe des Umgebungslichts – es füllt die Schattenseiten und entscheidet
## damit, wie dunkel es nachts überhaupt werden kann.
@export var ambient_color: Color = Color(0.6, 0.62, 0.64)

## Stärke des Umgebungslichts. Nachts bewusst **höher** als am Tag: das Raster
## muss lesbar bleiben, auch wenn die Sonne weg ist.
@export_range(0.0, 4.0, 0.01) var ambient_energy: float = 0.4

## Farbe des Himmels im Zenit.
@export var sky_top_color: Color = Color(0.38, 0.45, 0.55)

## Farbe des Himmels am Horizont.
@export var sky_horizon_color: Color = Color(0.65, 0.66, 0.67)

## Farbe der unteren Himmelshälfte – bei der Schrägsicht auf den Staat ist das
## der größte Teil dessen, was rings um die Plattform zu sehen ist. Ohne sie
## bliebe der Hintergrund tagsüber wie nachts derselbe graue Streifen.
@export var ground_color: Color = Color(0.35, 0.37, 0.35)

## Wie stark die Lichter an den bebauten Kacheln leuchten (0 = aus, 1 = voll).
## Die billigste Art zu zeigen, dass in den Gebäuden jemand wohnt.
@export_range(0.0, 1.0, 0.01) var window_glow: float = 0.0


## Blendet zwei Stützstellen ineinander. `t` ist der Anteil von `to` (0 = ganz
## `from`, 1 = ganz `to`). Statisch und seiteneffektfrei, damit sich die
## Überblendung ohne Szenenbaum prüfen lässt.
##
## Der Azimut wird über den **kürzeren** Weg gemischt: von 350° nach 10° geht es
## über 0° und nicht rückwärts über den halben Himmel.
static func blend(from: DayPhaseData, to: DayPhaseData, t: float) -> DayPhaseData:
	var mixed := DayPhaseData.new()
	if from == null or to == null:
		return mixed

	var amount: float = clampf(t, 0.0, 1.0)
	mixed.display_name = from.display_name if amount < 0.5 else to.display_name
	mixed.sun_elevation_deg = lerpf(from.sun_elevation_deg, to.sun_elevation_deg, amount)
	mixed.sun_azimuth_deg = from.sun_azimuth_deg + shortest_angle(
		from.sun_azimuth_deg, to.sun_azimuth_deg
	) * amount
	mixed.light_color = from.light_color.lerp(to.light_color, amount)
	mixed.light_energy = lerpf(from.light_energy, to.light_energy, amount)
	mixed.ambient_color = from.ambient_color.lerp(to.ambient_color, amount)
	mixed.ambient_energy = lerpf(from.ambient_energy, to.ambient_energy, amount)
	mixed.sky_top_color = from.sky_top_color.lerp(to.sky_top_color, amount)
	mixed.sky_horizon_color = from.sky_horizon_color.lerp(to.sky_horizon_color, amount)
	mixed.ground_color = from.ground_color.lerp(to.ground_color, amount)
	mixed.window_glow = lerpf(from.window_glow, to.window_glow, amount)
	return mixed


## Der kürzere Weg von `from` nach `to` auf dem Kreis, in Grad (-180 … 180).
static func shortest_angle(from: float, to: float) -> float:
	return fmod(fmod(to - from, 360.0) + 540.0, 360.0) - 180.0
