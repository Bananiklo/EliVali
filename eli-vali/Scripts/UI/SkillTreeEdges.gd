extends Control
class_name SkillTreeEdges
## Voraussetzungs- und Ausschluss-Kanten im Skill-Baum (HT-143, erweitert in
## HT-160).
##
## Reine Zeichenfläche unter den Karten: sie kennt keine Skills, nur fertige
## Linien-Segmente, die der `SkillTreeUI` aus dem Layout berechnet. Dadurch
## bleibt das Zeichnen frei von Spiellogik – und das Layout ohne Szene testbar.
##
## Drei Arten von Kanten, absichtlich klar unterscheidbar:
##  - **Voraussetzung** – waagerechte Verbindung von links nach rechts, in der
##    Farbe des Astes, zu dem die Kante führt (HT-160). Sie sagt „das kommt
##    danach".
##  - **Ausschluss** – Verbindung in der Negativ-Farbe zwischen den beiden Seiten
##    einer Weiche. Sie sagt „nur eins von beiden".
##  - **Fremder Ast** – ein kurzer Stummel mit Punkt am Kartenrand, wenn die
##    Voraussetzung im aktuellen Reiter gar nicht sichtbar ist (HT-160). Er sagt
##    „hier hängt noch etwas dran, aber woanders" – statt einer abgeschnittenen
##    Linie ins Nichts.

## Schlüssel der Kanten-Arten in den übergebenen Segmenten.
const KIND_REQUIRES: StringName = &"requires"
const KIND_EXCLUDES: StringName = &"excludes"
const KIND_EXTERNAL: StringName = &"external"

## Strichstärke der drei Kanten-Arten.
const REQUIRES_WIDTH: float = 2.0
const EXCLUDES_WIDTH: float = 3.0
const EXTERNAL_WIDTH: float = 3.0

## Deckkraft der Kanten – sie sind Orientierung, nicht Hauptsache.
const REQUIRES_ALPHA: float = 0.65
const EXCLUDES_ALPHA: float = 0.7

## Waagerechter Abstand, den eine Voraussetzungs-Kante gerade aus der Karte
## herausläuft, bevor sie zur Zielhöhe knickt. Ohne diesen Vorlauf würde sie
## direkt an der Kante abbiegen und wie ein Knick im Rahmen aussehen.
const ELBOW: float = 12.0

## Länge des Stummels und Radius des Punktes, mit denen eine Voraussetzung aus
## einem anderen Ast am Kartenrand angedeutet wird (HT-160).
const EXTERNAL_STUB: float = 14.0
const EXTERNAL_DOT: float = 4.0

# Array von Dictionaries:
#   {"from": Vector2, "to": Vector2, "kind": StringName, "color": Color}
# `color` ist optional; fehlt sie, gilt die Standardfarbe der Kanten-Art.
var _edges: Array = []


## Setzt die zu zeichnenden Segmente und fordert ein Neuzeichnen an.
func set_edges(edges: Array) -> void:
	_edges = edges
	queue_redraw()


func _draw() -> void:
	for edge in _edges:
		var from: Vector2 = edge["from"]
		var to: Vector2 = edge["to"]
		var kind: StringName = StringName(edge["kind"])
		match kind:
			KIND_EXCLUDES:
				_draw_excludes(from, to, _color_of(edge, UiTokens.COLOR_NEGATIVE, EXCLUDES_ALPHA))
			KIND_EXTERNAL:
				_draw_external(from, _color_of(edge, UiTokens.COLOR_TEXT_MUTED, 1.0))
			_:
				_draw_requires(from, to, _color_of(edge, UiTokens.COLOR_TEXT_MUTED, REQUIRES_ALPHA))


## Farbe eines Segments: die mitgegebene, sonst die Standardfarbe der Art. Die
## Deckkraft setzt in beiden Fällen diese Klasse – so bleibt „Kanten sind
## zurückgenommen" eine Eigenschaft der Zeichenfläche, nicht jedes Aufrufers.
func _color_of(edge: Dictionary, fallback: Color, alpha: float) -> Color:
	var color: Color = edge.get("color", fallback)
	color.a = alpha
	return color


## Voraussetzung: kurz gerade heraus, auf die Zielhöhe, kurz gerade hinein –
## ein rechtwinkliger Verlauf liest sich in einem Raster besser als eine Diagonale.
func _draw_requires(from: Vector2, to: Vector2, color: Color) -> void:
	var mid_x: float = (from.x + to.x) * 0.5
	var points := PackedVector2Array([
		from,
		Vector2(from.x + ELBOW, from.y),
		Vector2(mid_x, from.y),
		Vector2(mid_x, to.y),
		Vector2(to.x - ELBOW, to.y),
		to,
	])
	draw_polyline(points, color, REQUIRES_WIDTH)


## Ausschluss: eine Klammer links neben den beiden Karten. Bewusst kein Pfeil –
## die Beziehung hat keine Richtung, es geht nur eins von beiden.
func _draw_excludes(from: Vector2, to: Vector2, color: Color) -> void:
	var bracket_x: float = minf(from.x, to.x) - ELBOW
	var points := PackedVector2Array([
		from,
		Vector2(bracket_x, from.y),
		Vector2(bracket_x, to.y),
		to,
	])
	draw_polyline(points, color, EXCLUDES_WIDTH)


## Fremder Ast: ein kurzer Stummel nach links, an seinem Ende ein Punkt in der
## Farbe des Astes, aus dem die Voraussetzung kommt (HT-160). `from` ist der
## Anschlusspunkt an der Karte.
func _draw_external(from: Vector2, color: Color) -> void:
	var tip := Vector2(from.x - EXTERNAL_STUB, from.y)
	draw_line(from, tip, color, EXTERNAL_WIDTH)
	draw_circle(tip, EXTERNAL_DOT, color)
