extends Control
class_name SkillTreeEdges
## Voraussetzungs- und Ausschluss-Kanten im Skill-Baum (HT-143, Epic HT-E36).
##
## Reine Zeichenfläche unter den Karten: sie kennt keine Skills, nur fertige
## Linien-Segmente, die der `SkillTreeUI` aus dem Layout berechnet. Dadurch
## bleibt das Zeichnen frei von Spiellogik – und das Layout ohne Szene testbar.
##
## Zwei Arten von Kanten, absichtlich klar unterscheidbar:
##  - **Voraussetzung** – waagerechte Verbindung von links nach rechts, in der
##    gedämpften Textfarbe. Sie sagt „das kommt danach".
##  - **Ausschluss** – Verbindung in der Negativ-Farbe zwischen den beiden Seiten
##    einer Weiche. Sie sagt „nur eins von beiden".

## Schlüssel der beiden Kanten-Arten in den übergebenen Segmenten.
const KIND_REQUIRES: StringName = &"requires"
const KIND_EXCLUDES: StringName = &"excludes"

## Strichstärke der Voraussetzungs- und der Ausschluss-Kanten.
const REQUIRES_WIDTH: float = 2.0
const EXCLUDES_WIDTH: float = 3.0

## Deckkraft der Kanten – sie sind Orientierung, nicht Hauptsache.
const REQUIRES_ALPHA: float = 0.5
const EXCLUDES_ALPHA: float = 0.7

## Waagerechter Abstand, den eine Voraussetzungs-Kante gerade aus der Karte
## herausläuft, bevor sie zur Zielhöhe knickt. Ohne diesen Vorlauf würde sie
## direkt an der Kante abbiegen und wie ein Knick im Rahmen aussehen.
const ELBOW: float = 12.0

# Array von Dictionaries: {"from": Vector2, "to": Vector2, "kind": StringName}.
var _edges: Array = []


## Setzt die zu zeichnenden Segmente und fordert ein Neuzeichnen an.
func set_edges(edges: Array) -> void:
	_edges = edges
	queue_redraw()


func _draw() -> void:
	for edge in _edges:
		var from: Vector2 = edge["from"]
		var to: Vector2 = edge["to"]
		if StringName(edge["kind"]) == KIND_EXCLUDES:
			_draw_excludes(from, to)
		else:
			_draw_requires(from, to)


## Voraussetzung: kurz gerade heraus, auf die Zielhöhe, kurz gerade hinein –
## ein rechtwinkliger Verlauf liest sich in einem Raster besser als eine Diagonale.
func _draw_requires(from: Vector2, to: Vector2) -> void:
	var color := UiTokens.COLOR_TEXT_MUTED
	color.a = REQUIRES_ALPHA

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
func _draw_excludes(from: Vector2, to: Vector2) -> void:
	var color := UiTokens.COLOR_NEGATIVE
	color.a = EXCLUDES_ALPHA

	var bracket_x: float = minf(from.x, to.x) - ELBOW
	var points := PackedVector2Array([
		from,
		Vector2(bracket_x, from.y),
		Vector2(bracket_x, to.y),
		to,
	])
	draw_polyline(points, color, EXCLUDES_WIDTH)
