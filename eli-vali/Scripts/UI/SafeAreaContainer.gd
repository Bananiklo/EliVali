extends MarginContainer
class_name SafeAreaContainer
## Hält UI-Ränder aus dem sicheren Anzeigebereich fern (HT-84, Epic HT-E22).
##
## Bildschirmfüllender `MarginContainer`, dessen vier Ränder sich aus zwei
## Anteilen zusammensetzen: dem festen `base_margin` (dem üblichen
## Sicherheitsabstand aus den `UiTokens`, wie ihn `UiBuild.screen_margin()`
## bisher allein gesetzt hat) plus dem, was die Safe-Area des Geräts auf der
## jeweiligen Seite zusätzlich verlangt – Notch, Kamera-Ausschnitt, abgerundete
## Ecken. `UiBuild.screen_margin()` baut seither diesen Container statt eines
## einfachen `MarginContainer`, damit HUD (HT-62), Bau-Leiste (HT-64),
## Platzier-Leiste (HT-65), Gebäude-Panel (HT-66) und Skill-Tree (HT-70) ihn
## automatisch mitbekommen. `Toast` (HT-71) hat keinen MarginContainer und holt
## sich die Ränder stattdessen direkt über `get_insets()`.
##
## Reagiert auf `size_changed` des Fensters – der einzige verlässliche Haken für
## einen Orientierungswechsel auf dem Gerät.

## Nur Android und iOS liefern echte Safe-Area-Daten; `DisplayServer` fällt auf
## anderen Plattformen auf `screen_get_usable_rect()` zurück – Bildschirm- statt
## Fenster-Koordinaten, auf dem Desktop u. a. fälschlich um die Taskleiste
## verkleinert (godot#99809). Deshalb hier bewusst kein Rand statt eines aus
## dieser Plattform-Eigenart geratenen.
const _SAFE_AREA_PLATFORMS: PackedStringArray = ["Android", "iOS"]

## Fester Sicherheitsabstand (typischerweise ein `UiTokens.SPACE_*`-Wert), auf
## den die Safe-Area-Ränder oben draufkommen.
@export var base_margin: int = 0:
	set(value):
		base_margin = value
		_apply()


func _ready() -> void:
	get_window().size_changed.connect(_on_window_resized)
	_apply()


func _on_window_resized() -> void:
	_apply()


func _apply() -> void:
	if not is_inside_tree():
		return
	var insets := get_insets(get_window())
	add_theme_constant_override("margin_left", base_margin + insets.x)
	add_theme_constant_override("margin_top", base_margin + insets.y)
	add_theme_constant_override("margin_right", base_margin + insets.z)
	add_theme_constant_override("margin_bottom", base_margin + insets.w)


## Rand zwischen sicherer Fläche und Bildschirmrand je Seite (links, oben,
## rechts, unten) in den Control-Koordinaten von `window`. `DisplayServer`
## liefert die Safe-Area in physischen Fenster-Pixeln, unabhängig vom
## Content-Scaling (godot#74835) – `get_stretch_transform()` rechnet sie in die
## UI-Koordinaten um, die HT-85 mit einer Referenzauflösung belegt. Ohne
## Safe-Area-Info (jede Desktop-Plattform) liefert diese Funktion
## `Vector4i.ZERO`.
static func get_insets(window: Window) -> Vector4i:
	if window == null or not _SAFE_AREA_PLATFORMS.has(OS.get_name()):
		return Vector4i.ZERO

	var window_id := window.get_window_id()
	var window_rect := Rect2i(
		DisplayServer.window_get_position(window_id), DisplayServer.window_get_size(window_id)
	)

	var safe_area: Rect2i = DisplayServer.get_display_safe_area().intersection(window_rect)
	if safe_area.size.x <= 0 or safe_area.size.y <= 0:
		return Vector4i.ZERO
	safe_area.position -= window_rect.position

	var to_logical := window.get_stretch_transform().affine_inverse()
	var top_left: Vector2 = to_logical * Vector2(safe_area.position)
	var bottom_right: Vector2 = to_logical * Vector2(safe_area.end)
	var logical_size: Vector2 = window.get_visible_rect().size

	return Vector4i(
		maxi(0, roundi(top_left.x)),
		maxi(0, roundi(top_left.y)),
		maxi(0, roundi(logical_size.x - bottom_right.x)),
		maxi(0, roundi(logical_size.y - bottom_right.y))
	)
