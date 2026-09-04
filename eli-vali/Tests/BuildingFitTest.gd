extends SceneTree
## Selbsttest der zell-normierten Gebäude-Größe (HT-155) und der Standort-
## Vielfalt (HT-159), Epic HT-E40.
##
## Ausführen:
##   Godot --headless --script res://Tests/BuildingFitTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Der Kern ist eine Zusage, die man einem Spieler geben können muss: **ein
## Gebäude verlässt seine Kacheln nie.** Der Test prüft das nicht an der Formel,
## sondern an der Geometrie – er baut jedes Modell aus `Data/Buildings/` in jeder
## Stufe wirklich auf, lässt `Building.fit_model()` darüber laufen und misst
## anschließend die tatsächliche Bounding-Box gegen die belegte Fläche. Damit
## fällt auch ein neu exportiertes Modell auf, dessen Maßstab nicht stimmt.
##
## Gerendert wird dabei nichts: Bounding-Boxen stehen im Mesh, nicht auf dem
## Bildschirm – der Test läuft darum auch `--headless`.

## Zahlen-Toleranz beim Vergleich von Weltmaßen (Fließkomma-Rundung).
const EPSILON: float = 0.0005

## Zelle, auf der die Einzelprüfungen stattfinden. Bewusst nicht (0,0): so fällt
## auf, wenn irgendwo doch mit der Zelle statt mit dem Bereichsmittelpunkt
## gerechnet wird.
const TEST_CELL: Vector2i = Vector2i(3, 7)

var _failures: int = 0


func _initialize() -> void:
	var catalog := BuildingCatalog.new()
	catalog.reload()

	_test_fit_scale_rules()
	_test_fill_grows_with_level(catalog)
	_test_every_model_stays_in_its_cells(catalog)
	_test_placeholder_stays_in_its_cell()
	_test_variation_is_deterministic()
	_test_variation_stays_in_bounds()
	_test_upgrade_keeps_the_rotation(catalog)
	_test_variation_can_be_switched_off(catalog)

	catalog.free()

	if _failures == 0:
		print("BuildingFitTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("BuildingFitTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- Die reine Rechenregel (ohne Szene) -------------------------------------

## `fit_scale` normiert auf die **engere** Kante und lässt die Höhe in Ruhe.
func _test_fit_scale_rules() -> void:
	var cell: float = GridState.CELL_SIZE

	# Ein 2×2×2-Klotz auf einer 1×1-Zelle bei vollem Füllgrad: halbe Größe.
	var factor: float = Building.fit_scale(Vector3(2.0, 2.0, 2.0), Vector2i.ONE, 1.0, 1.0)
	_check(is_equal_approx(factor * 2.0, cell), "2 Einheiten breit -> genau eine Zelle breit")

	# Die Höhe wird nicht geklemmt: ein Hochhaus darf hoch sein.
	var tall: float = Building.fit_scale(Vector3(2.0, 40.0, 2.0), Vector2i.ONE, 1.0, 1.0)
	_check(is_equal_approx(tall, factor), "die Hoehe aendert den Massstab nicht")

	# Die längere Grundriss-Kante entscheidet, sonst ragte die andere hinaus.
	var wide: float = Building.fit_scale(Vector3(4.0, 1.0, 2.0), Vector2i.ONE, 1.0, 1.0)
	_check(is_equal_approx(wide * 4.0, cell), "die breitere Kante fuellt die Zelle")

	# Mehrfeld-Gebäude rechnen mit ihrer echten Grundfläche, nicht mit 1×1.
	var big: float = Building.fit_scale(Vector3(2.0, 2.0, 2.0), Vector2i(2, 2), 1.0, 1.0)
	_check(is_equal_approx(big, factor * 2.0), "2x2-Grundflaeche -> doppelter Massstab")

	# Der Füllgrad geht linear ein.
	var half: float = Building.fit_scale(Vector3(2.0, 2.0, 2.0), Vector2i.ONE, 0.5, 1.0)
	_check(is_equal_approx(half, factor * 0.5), "halber Fuellgrad -> halber Massstab")

	# `model_scale` bleibt als reiner Feinkorrektur-Faktor obendrauf.
	var fine: float = Building.fit_scale(Vector3(2.0, 2.0, 2.0), Vector2i.ONE, 1.0, 0.5)
	_check(is_equal_approx(fine, factor * 0.5), "model_scale wirkt als Faktor")

	# Ohne messbare Grundfläche gibt es nichts zu normieren.
	_check(
		is_equal_approx(Building.fit_scale(Vector3.ZERO, Vector2i.ONE, 1.0, 0.7), 0.7),
		"leeres Modell -> nur der Feinkorrektur-Faktor"
	)


# --- Die Zusage: nichts ragt in die Nachbarzelle ----------------------------

## Jedes Gebäude aus `Data/Buildings/` bleibt auf **jeder** Stufe innerhalb
## seiner Zellen – gemessen an der echten Bounding-Box des echten Modells.
func _test_every_model_stays_in_its_cells(catalog: BuildingCatalog) -> void:
	for data in catalog.get_all():
		for level in range(1, data.effective_max_level() + 1):
			var bounds := _bounds_of(data, level, TEST_CELL)
			if bounds.size == Vector3.ZERO:
				_check(false, "'%s' Stufe %d: kein messbares Modell" % [data.id, level])
				continue
			_check_within_cells(bounds, data.get_footprint(), "'%s' Stufe %d" % [data.id, level])

			# Und es steht auf dem Boden, statt zu schweben oder einzusinken.
			_check(
				absf(bounds.position.y) <= EPSILON,
				"'%s' Stufe %d sitzt auf dem Boden (y = %.4f)" % [data.id, level, bounds.position.y]
			)


## Der Ausbau ist sichtbar: die Grundfläche eines Gebäudes wächst von Stufe zu
## Stufe. Geprüft mit ausgeschalteter Streuung, damit die Aussage die Regel
## trifft und nicht den Zufallswert einer Zelle.
func _test_fill_grows_with_level(catalog: BuildingCatalog) -> void:
	for data in catalog.get_all():
		if data.effective_max_level() < 2:
			continue
		var straight := data.duplicate() as BuildingData
		straight.allow_variation = false

		var previous: float = 0.0
		for level in range(1, straight.effective_max_level() + 1):
			var bounds := _bounds_of(straight, level, TEST_CELL)
			var ground: float = maxf(bounds.size.x, bounds.size.z)
			_check(
				ground > previous,
				"'%s': Stufe %d fuellt mehr Grundflaeche als die vorige" % [data.id, level]
			)
			previous = ground


## Der Platzhalter-Würfel folgt derselben Regel – kein Sonderweg für Gebäude
## ohne Modell.
func _test_placeholder_stays_in_its_cell() -> void:
	var data := BuildingData.new()
	data.id = &"platzhalter"
	data.max_level = 4

	var mesh: Mesh = Building.placeholder_mesh(data)
	var box: AABB = mesh.get_aabb()
	for level in range(1, 5):
		var factor: float = Building.fit_scale(
			box.size, data.get_footprint(), BuildingData.cell_fill_for(level, 4), data.model_scale
		)
		var width: float = maxf(box.size.x, box.size.z) * factor
		_check(
			width <= GridState.CELL_SIZE + EPSILON,
			"Platzhalter Stufe %d bleibt in seiner Zelle (%.4f)" % [level, width]
		)


# --- Standort-Vielfalt (HT-159) ---------------------------------------------

## Gleiche Zelle + gleiche id ergeben immer dasselbe Ergebnis – kein `randi()`.
## Genau das lässt einen geladenen Spielstand wieder so aussehen wie den
## gespeicherten.
func _test_variation_is_deterministic() -> void:
	var first: int = Building.variation_seed(&"house", Vector2i(4, 9))
	_check(first == Building.variation_seed(&"house", Vector2i(4, 9)), "gleiche Zelle -> gleicher Wert")
	_check(
		first != Building.variation_seed(&"house", Vector2i(9, 4)),
		"vertauschte Koordinaten -> anderer Wert"
	)
	_check(
		first != Building.variation_seed(&"office", Vector2i(4, 9)),
		"anderer Gebaeudetyp -> anderer Wert"
	)

	# Über das ganze Grid kommen tatsächlich alle vier Drehungen vor – sonst
	# stünde der Staat trotz Streuung wieder im Gleichschritt.
	var seen: Dictionary = {}
	for x in GridState.GRID_SIZE:
		for y in GridState.GRID_SIZE:
			var value: int = Building.variation_seed(&"house", Vector2i(x, y))
			seen[Building.variation_rotation_steps(value, Vector2i.ONE)] = true
	_check(seen.size() == 4, "alle vier Vierteldrehungen kommen im Grid vor (sind %d)" % seen.size())


## Die Streuung hält sich an ihre Grenzen – und ein rechteckiger Grundriss dreht
## nur um 180°, weil eine Vierteldrehung Breite und Tiefe tauschen würde.
func _test_variation_stays_in_bounds() -> void:
	for x in GridState.GRID_SIZE:
		for y in GridState.GRID_SIZE:
			var value: int = Building.variation_seed(&"house", Vector2i(x, y))

			var steps: int = Building.variation_rotation_steps(value, Vector2i.ONE)
			_check(steps >= 0 and steps <= 3, "Drehung bleibt eine Vierteldrehung (%d)" % steps)

			var rect: int = Building.variation_rotation_steps(value, Vector2i(2, 1))
			_check(rect == 0 or rect == 2, "rechteckiger Grundriss dreht nur halb (%d)" % rect)

			var scale_factor: float = Building.variation_scale(value)
			_check(
				absf(scale_factor - 1.0) <= Building.VARIATION_SCALE + EPSILON,
				"Groessen-Streuung bleibt unter +/-%d %%" % int(Building.VARIATION_SCALE * 100.0)
			)

			var offset: Vector2 = Building.variation_offset(value)
			_check(
				absf(offset.x) <= Building.VARIATION_OFFSET + EPSILON
					and absf(offset.y) <= Building.VARIATION_OFFSET + EPSILON,
				"Versatz bleibt unter +/-%d %% einer Zelle" % int(Building.VARIATION_OFFSET * 100.0)
			)


## Ein Ausbau ändert die Ausrichtung nicht: es bleibt dasselbe Gebäude, es wird
## nur größer. Und auch mit Streuung verlässt es seine Zellen nie.
func _test_upgrade_keeps_the_rotation(catalog: BuildingCatalog) -> void:
	var house := catalog.get_data(&"house")
	if house == null:
		_check(false, "Haus im Katalog gefunden")
		return

	for x in GridState.GRID_SIZE:
		var cell := Vector2i(x, 5)
		var first := _holder_of(house, 1, cell)
		var last := _holder_of(house, house.effective_max_level(), cell)
		_check(
			is_equal_approx(first.rotation.y, last.rotation.y),
			"Haus auf %s: der Ausbau dreht das Gebaeude nicht" % cell
		)
		first.get_parent().free()
		last.get_parent().free()


## Je `BuildingData` abschaltbar: das Rathaus steht gerade und mittig.
func _test_variation_can_be_switched_off(catalog: BuildingCatalog) -> void:
	var town_hall := catalog.get_data(&"town_hall")
	if town_hall == null:
		_check(false, "Rathaus im Katalog gefunden")
		return

	_check(not town_hall.allow_variation, "Rathaus hat die Streuung aus")
	for level in range(1, town_hall.effective_max_level() + 1):
		var holder := _holder_of(town_hall, level, TEST_CELL)
		_check(is_zero_approx(holder.rotation.y), "Rathaus Stufe %d steht gerade" % level)
		_check(
			is_zero_approx(holder.position.x) and is_zero_approx(holder.position.z),
			"Rathaus Stufe %d steht mittig auf seinen Zellen" % level
		)
		holder.get_parent().free()


# --- Werkzeug ---------------------------------------------------------------

## Baut das Modell einer Stufe wirklich auf, passt es wie im Spiel ein und gibt
## den Halter zurück. Der Aufrufer räumt über `holder.get_parent()` ab.
func _holder_of(data: BuildingData, level: int, cell: Vector2i) -> Node3D:
	# Die Bühne steht im Mittelpunkt der belegten Zellen – wie das Building
	# selbst. Alles, was danach in ihren Koordinaten liegt, ist der Versatz zur
	# Zellmitte.
	var stage := Node3D.new()
	root.add_child(stage)

	var holder := Node3D.new()
	stage.add_child(holder)

	var scene: PackedScene = data.model_scene_for(level)
	if scene != null:
		var content := scene.instantiate() as Node3D
		holder.add_child(content)
		Building.center_model_content(content)
	else:
		var instance := MeshInstance3D.new()
		var mesh: Mesh = Building.placeholder_mesh(data)
		instance.mesh = mesh
		instance.position = Vector3(0.0, -mesh.get_aabb().position.y, 0.0)
		holder.add_child(instance)

	Building.fit_model(holder, Building.merged_aabb(holder).size, data, level, cell)
	return holder


## Bounding-Box eines eingepassten Gebäudes, relativ zum Mittelpunkt seiner
## Zellen. Räumt hinter sich auf.
func _bounds_of(data: BuildingData, level: int, cell: Vector2i) -> AABB:
	var holder := _holder_of(data, level, cell)
	var stage: Node3D = holder.get_parent()
	var bounds: AABB = Building.merged_aabb(stage)
	stage.free()
	return bounds


## Liegt die Grundfläche der Box innerhalb der belegten Zellen? Die Höhe ist
## bewusst nicht Teil der Prüfung.
func _check_within_cells(bounds: AABB, footprint: Vector2i, label: String) -> void:
	var half: Vector2 = Vector2(float(footprint.x), float(footprint.y)) * GridState.CELL_SIZE * 0.5
	_check(
		bounds.position.x >= -half.x - EPSILON and bounds.end.x <= half.x + EPSILON,
		"%s bleibt in der Breite in seinen Zellen (%.4f .. %.4f, erlaubt +/-%.4f)"
			% [label, bounds.position.x, bounds.end.x, half.x]
	)
	_check(
		bounds.position.z >= -half.y - EPSILON and bounds.end.z <= half.y + EPSILON,
		"%s bleibt in der Tiefe in seinen Zellen (%.4f .. %.4f, erlaubt +/-%.4f)"
			% [label, bounds.position.z, bounds.end.z, half.y]
	)
