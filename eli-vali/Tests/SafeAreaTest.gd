extends SceneTree
## Selbsttest des Safe-Area-Containers (HT-84, Epic HT-E22).
##
## Ausführen:
##   Godot --headless --script res://Tests/SafeAreaTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Läuft headless auf dem Desktop, wo `DisplayServer.get_display_safe_area()`
## keine echten Geräte-Daten liefert (nur Android/iOS implementieren das) –
## genau der Fall, den HT-84 als „kein zusätzlicher Rand" verlangt. Die
## Umrechnung der physischen Safe-Area über `get_stretch_transform()`
## (godot#74835) lässt sich ohne echtes Gerät nicht sinnvoll prüfen und bleibt
## darum außen vor; dass HUD & Co. den Container tatsächlich einsetzen, prüft
## `GameUiTest.gd` an der echten `World.tscn`.
##
## Braucht wie `GameUiTest.gd` einen verarbeiteten Frame: in einem
## `SceneTree`-Skript laufen die `_ready`-Aufrufe der in `_initialize`
## eingehängten Container erst danach.

var _failures: int = 0
var _frames: int = 0
var _container: SafeAreaContainer


func _initialize() -> void:
	_test_desktop_fallback_is_zero()

	_container = SafeAreaContainer.new()
	_container.base_margin = 12
	root.add_child(_container)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false # eine Runde, damit `_ready` durch ist

	_test_base_margin_applies()
	_test_base_margin_change_recomputes()
	_test_reacts_to_window_resize()
	_container.free()

	if _failures == 0:
		print("SafeAreaTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SafeAreaTest: %d Fehler." % _failures)
		quit(1)
	return true


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Ohne Safe-Area-Information (jede Desktop-Plattform, auch dieser Testlauf)
## liefert `get_insets()` lauter Nullen.
func _test_desktop_fallback_is_zero() -> void:
	var insets := SafeAreaContainer.get_insets(root)
	_check(insets == Vector4i.ZERO, "Desktop ohne Safe-Area-Info liefert Vector4i.ZERO (ist %s)" % insets)
	_check(SafeAreaContainer.get_insets(null) == Vector4i.ZERO, "get_insets(null) liefert Vector4i.ZERO statt abzustuerzen")


## Ohne zusätzliche Insets bleibt es beim `base_margin` auf allen vier Seiten.
func _test_base_margin_applies() -> void:
	for side in ["left", "top", "right", "bottom"]:
		var value: int = _container.get_theme_constant("margin_" + side)
		_check(value == 12, "margin_%s = base_margin auf dem Desktop (ist %d)" % [side, value])


## Ein späteres Setzen von `base_margin` zieht die Ränder sofort nach – die
## Grundlage dafür, dass ein Orientierungswechsel sie neu berechnen kann.
func _test_base_margin_change_recomputes() -> void:
	_container.base_margin = 20
	_check(_container.get_theme_constant("margin_left") == 20, "base_margin-Aenderung wirkt sofort")

	_container.base_margin = 4
	_check(_container.get_theme_constant("margin_left") == 4, "erneute base_margin-Aenderung wirkt wieder sofort")


## Der Container hängt sich an `size_changed` des Fensters – Grundlage für
## Orientierungswechsel auf dem Gerät.
func _test_reacts_to_window_resize() -> void:
	_check(
		root.size_changed.is_connected(_container._on_window_resized),
		"Container haengt an size_changed des Fensters"
	)
