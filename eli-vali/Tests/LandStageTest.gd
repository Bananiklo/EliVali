extends SceneTree
## Selbsttest der Ausbaustufen des Staatsgebiets (Epic HT-E29).
##
## Drei Fragen: Passen die Stufen in `Data/LandStages/` zum Grid – Startfläche,
## Reihenfolge, größte Stufe? Wächst die bebaubare Fläche wirklich mit der Stufe
## des Rathauses, ohne dass ein geladener Spielstand dabei eine Meldung auslöst?
## Und liegt die Karte jeder Stufe danach noch **an derselben Stelle** – auf dem
## Weltursprung, auf dem auch das Grid zentriert ist?
##
## Ausführen:
##   Godot --headless --script res://Tests/LandStageTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.

## Zahlen-Toleranz beim Vergleich von Weltmaßen (Fließkomma-Rundung, plus etwas
## Luft für die Kantenlänge der Kacheln aus dem Export).
const EPSILON: float = 0.01

var _failures: int = 0
var _frames: int = 0

# Vom Signal `stage_reached` gezählte Meldungen.
var _reached: int = 0


## Gearbeitet wird gegen die echten Autoloads: der `LandStageManager` überträgt
## seine Fläche an den `GridManager`, und diese Kopplung ist der halbe
## Ticket-Inhalt. Erst nach einer Runde Hauptschleife stehen beide bereit.
func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false

	var grid := root.get_node("GridManager") as GridState
	var stages := root.get_node("LandStageManager") as LandStageLedger

	_test_catalog(stages)
	_test_stages_fit_the_grid(stages)
	_test_stage_for_level(stages)
	_test_area_for_level(stages)
	_test_apply_grows_the_area(grid, stages)
	_test_every_stage_applies(grid, stages)
	_test_restore_is_silent(grid, stages)
	_test_maps_stay_centered(stages)

	stages.restore_for_town_hall_level(1)

	if _failures == 0:
		print("LandStageTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("LandStageTest: %d Fehler." % _failures)
		quit(1)
	return true


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Der Katalog lädt alle `.tres` aus `Data/LandStages/`, aufsteigend nach der
## verlangten Rathaus-Stufe.
func _test_catalog(stages: LandStageLedger) -> void:
	var all := stages.get_all()
	_check(all.size() >= 2, "es gibt mindestens zwei Ausbaustufen (sind %d)" % all.size())

	# **Jede** Datei muss ankommen, nicht nur „genug" davon. Eine Stufe, die
	# beim Laden wegfällt, ist sonst unsichtbar: der Katalog sieht gesund aus,
	# die Regel rechnet sauber – und das Staatsgebiet hört einfach eine Stufe
	# früher auf. Genau so ist die 20x20-Stufe verschwunden (eine `.tres` mit
	# einer UID, die auf den alten Ort ihrer `.glb` zeigte: die Datei liess sich
	# nicht laden und wurde stillschweigend uebersprungen).
	var files: int = _stage_file_count()
	_check(
		all.size() == files,
		"alle %d Dateien in %s sind geladen (sind %d)"
			% [files, LandStageLedger.STAGES_DIR, all.size()]
	)

	var previous: LandStageData = null
	for stage in all:
		_check(stage.id != &"", "jede Stufe hat eine id")
		_check(not stage.display_name.is_empty(), "Stufe '%s' hat einen Anzeigenamen" % stage.id)
		_check(stage.required_town_hall_level >= 1, "Stufe '%s' verlangt eine gueltige Rathaus-Stufe" % stage.id)
		if previous != null:
			_check(
				stage.required_town_hall_level > previous.required_town_hall_level,
				"'%s' kommt nach '%s'" % [stage.id, previous.id]
			)
			_check(
				stage.area_size > previous.area_size,
				"'%s' bringt mehr Flaeche als '%s'" % [stage.id, previous.id]
			)
		previous = stage


## Die Stufen und das Grid müssen zueinander passen: die erste ist die
## Startfläche, die letzte füllt das Grid genau aus.
func _test_stages_fit_the_grid(stages: LandStageLedger) -> void:
	var all := stages.get_all()
	if all.is_empty():
		return

	var first: LandStageData = all[0]
	_check(first.required_town_hall_level == 1, "die erste Stufe gilt ab Rathaus-Stufe 1")
	_check(
		first.area_size == GridState.START_AREA_SIZE,
		"und ist genau die Startflaeche des Grids (%d statt %d)"
			% [first.area_size, GridState.START_AREA_SIZE]
	)
	_check(first.map_scene != null, "die Startflaeche bringt ihre Plattform mit")

	var last: LandStageData = all[all.size() - 1]
	_check(
		last.area_size == GridState.GRID_SIZE,
		"die groesste Stufe fuellt das Grid genau aus (%d statt %d)"
			% [last.area_size, GridState.GRID_SIZE]
	)

	# Und das Rathaus muss die verlangte Stufe ueberhaupt erreichen koennen –
	# sonst waere die letzte Ausbaustufe totes Bauland.
	var town_hall := (root.get_node("BuildingRegistry") as BuildingCatalog).get_data(&"town_hall")
	_check(
		town_hall != null and town_hall.effective_max_level() >= last.required_town_hall_level,
		"das Rathaus reicht bis Stufe %d (ist %d)"
			% [last.required_town_hall_level, town_hall.effective_max_level() if town_hall != null else 0]
	)


## `stage_for_level` liefert die letzte erfüllte Stufe – die reine Regel dahinter.
func _test_stage_for_level(stages: LandStageLedger) -> void:
	var all := stages.get_all()
	var first: LandStageData = all[0]
	var second: LandStageData = all[1]

	_check(LandStageData.stage_for_level(all, 0) == null, "ohne Rathaus gilt keine Stufe")
	_check(LandStageData.stage_for_level(all, 1) == first, "Stufe 1 -> Startflaeche")
	_check(
		LandStageData.stage_for_level(all, second.required_town_hall_level - 1) == first,
		"eine Stufe vor der Erweiterung gilt noch die Startflaeche"
	)
	_check(
		LandStageData.stage_for_level(all, second.required_town_hall_level) == second,
		"genau auf der verlangten Stufe greift die Erweiterung"
	)
	_check(
		LandStageData.stage_for_level(all, 999) == all[all.size() - 1],
		"ueber allen Bedingungen gilt die groesste Stufe"
	)
	_check(
		LandStageData.stage_for_level([] as Array[LandStageData], 5) == null,
		"ohne Katalog gibt es keine Stufe"
	)


## `area_for_level` klemmt aufs Grid und fällt ohne Stufe auf die Startfläche.
func _test_area_for_level(stages: LandStageLedger) -> void:
	var all := stages.get_all()
	_check(
		LandStageData.area_for_level(all, 0, GridState.START_AREA_SIZE) == GridState.START_AREA_SIZE,
		"ohne erfuellte Stufe gilt die Startflaeche"
	)
	_check(
		LandStageData.area_for_level(all, 1, 0) == all[0].area_size,
		"mit Stufe gilt ihre Kantenlaenge"
	)
	_check(
		LandStageData.area_for_level(all, 999, 0) <= GridState.GRID_SIZE,
		"und nie mehr, als das Grid hergibt"
	)


## Der Kern des Epics: eine höhere Rathaus-Stufe vergrößert das Staatsgebiet,
## und der Aufstieg meldet sich genau einmal.
func _test_apply_grows_the_area(grid: GridState, stages: LandStageLedger) -> void:
	stages.restore_for_town_hall_level(1)
	var before: int = grid.get_active_area_size()
	_check(
		before == GridState.START_AREA_SIZE,
		"mit Rathaus-Stufe 1 gilt die Startflaeche (ist %d)" % before
	)

	var second: LandStageData = stages.get_all()[1]
	_check(
		stages.next_town_hall_level() == second.required_town_hall_level,
		"der naechste Ausbau steht an (Rathaus-Stufe %d)" % stages.next_town_hall_level()
	)

	_reached = 0
	var handler := func(_stage: LandStageData) -> void: _reached += 1
	stages.stage_reached.connect(handler)

	stages.apply_for_town_hall_level(second.required_town_hall_level)
	_check(
		grid.get_active_area_size() == second.area_size,
		"das Staatsgebiet waechst auf %d (ist %d)" % [second.area_size, grid.get_active_area_size()]
	)
	_check(stages.get_current() == second, "und die Stufe gilt als erreicht")
	_check(_reached == 1, "der Aufstieg meldet sich genau einmal (ist %d)" % _reached)

	stages.apply_for_town_hall_level(second.required_town_hall_level)
	_check(_reached == 1, "dieselbe Stufe noch einmal meldet sich nicht")

	# Die neue Flaeche ist auch wirklich bebaubar.
	var margin: int = (GridState.GRID_SIZE - second.area_size) / 2
	_check(grid.is_active_cell(Vector2i(margin, margin)), "die neue Ecke ist bebaubar")

	stages.stage_reached.disconnect(handler)


## **Jede** Stufe greift bei ihrer Rathaus-Stufe – nicht nur die zweite.
##
## `_test_apply_grows_the_area` prüft den ersten Aufstieg gründlich; hier geht es
## um die Vollständigkeit. Anlass war die Frage „warum wurde die Karte bei
## Rathaus 10 nicht mehr größer?" – und die lässt sich am Katalog allein nicht
## beantworten, weil dort jede Stufe für sich richtig aussieht. Geprüft wird
## darum die ganze Reihe: Stufe setzen, Fläche nachmessen, und zwei
## gegenüberliegende Ecken der neuen Fläche müssen wirklich bebaubar sein.
func _test_every_stage_applies(grid: GridState, stages: LandStageLedger) -> void:
	stages.restore_for_town_hall_level(1)

	for stage in stages.get_all():
		stages.apply_for_town_hall_level(stage.required_town_hall_level)
		_check(
			stages.get_current() == stage,
			"Rathaus-Stufe %d laesst '%s' gelten (gilt '%s')"
				% [
					stage.required_town_hall_level,
					stage.id,
					stages.get_current().id if stages.get_current() != null else "-"
				]
		)
		_check(
			grid.get_active_area_size() == stage.area_size,
			"'%s' macht das Staatsgebiet %d Felder breit (ist %d)"
				% [stage.id, stage.area_size, grid.get_active_area_size()]
		)

		# Beide Ecken, nicht nur eine: eine mittig gesetzte Flaeche faellt sonst
		# erst auf, wenn sie in die falsche Richtung gewachsen ist.
		var margin: int = (GridState.GRID_SIZE - stage.area_size) / 2
		var far: int = GridState.GRID_SIZE - margin - 1
		_check(
			grid.is_active_cell(Vector2i(margin, margin))
				and grid.is_active_cell(Vector2i(far, far)),
			"und beide gegenueberliegenden Ecken von '%s' sind bebaubar" % stage.id
		)

	stages.restore_for_town_hall_level(1)


## Ein geladener Spielstand ist kein Ereignis: die Fläche steht, die Meldung
## bleibt aus (HT-116).
func _test_restore_is_silent(grid: GridState, stages: LandStageLedger) -> void:
	stages.restore_for_town_hall_level(1)

	_reached = 0
	var handler := func(_stage: LandStageData) -> void: _reached += 1
	stages.stage_reached.connect(handler)

	var last: LandStageData = stages.get_all()[stages.get_all().size() - 1]
	stages.restore_for_town_hall_level(last.required_town_hall_level)

	_check(
		grid.get_active_area_size() == last.area_size,
		"das Laden setzt die Flaeche der gespeicherten Stufe (ist %d)" % grid.get_active_area_size()
	)
	_check(_reached == 0, "und meldet dabei nichts (sind %d Meldungen)" % _reached)
	_check(stages.next_town_hall_level() == 0, "auf der letzten Stufe steht kein Ausbau mehr an")

	stages.stage_reached.disconnect(handler)


## Die Karten der Stufen liegen alle auf demselben Mittelpunkt (HT-E29).
##
## Der Grund für die Prüfung: die `.glb`s sind in Blender **nebeneinander**
## modelliert (die 16×16-Karte mit +32 auf X, die 20×20-Karte mit +70), damit man
## sie in einer Datei-Reihe vergleichen kann. Ungerichtet eingehängt landet die
## neue Karte beim Rathaus-Upgrade also weit neben dem Staatsgebiet, und unter
## den bereits gebauten Häusern ist nichts mehr. `StateMap.center_platform()`
## rückt sie zurecht – hier wird nachgemessen, für jede Stufe und nicht nur für
## die, die es damals betraf.
##
## Gemessen wird am Kachelfeld der Karte, nicht am Modell insgesamt: die Deko am
## Rand darf ruhig unsymmetrisch stehen, die bebaubare Fläche nicht.
func _test_maps_stay_centered(stages: LandStageLedger) -> void:
	for stage in stages.get_all():
		if stage.map_scene == null:
			continue

		var holder := Node3D.new()
		root.add_child(holder)
		var platform := stage.map_scene.instantiate() as Node3D
		holder.add_child(platform)
		StateMap.center_platform(platform)

		var local: AABB = StateMap.tiles_bounds(platform)
		_check(local.size != Vector3.ZERO, "Karte '%s' bringt ein Kachelfeld mit" % stage.id)
		if local.size != Vector3.ZERO:
			var center: Vector3 = platform.global_transform * local.get_center()
			_check(
				absf(center.x) <= EPSILON and absf(center.z) <= EPSILON,
				"Karte '%s' liegt mittig auf dem Ursprung (ist %.3f / %.3f)"
					% [stage.id, center.x, center.z]
			)

			# Und sie ist so groß, wie die Stufe behauptet – sonst deckt die
			# Karte die bebaubare Flaeche nicht, egal wie mittig sie liegt.
			var expected: float = float(stage.area_size) * GridState.CELL_SIZE
			_check(
				absf(local.size.x - expected) <= EPSILON
					and absf(local.size.z - expected) <= EPSILON,
				"Karte '%s' misst %d Zellen (ist %.3f x %.3f)"
					% [stage.id, stage.area_size, local.size.x, local.size.z]
			)

		holder.free()


## Anzahl der `.tres` im Stufen-Ordner – die Sollzahl für den Katalog.
func _stage_file_count() -> int:
	var dir := DirAccess.open(LandStageLedger.STAGES_DIR)
	if dir == null:
		return 0
	var count: int = 0
	for file_name in dir.get_files():
		if file_name.trim_suffix(".remap").ends_with(".tres"):
			count += 1
	return count

