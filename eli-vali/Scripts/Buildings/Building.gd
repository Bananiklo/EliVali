extends Node3D
class_name Building
## Generisches Gebäude für die Szene. Statt pro Gebäudetyp eine eigene Szene zu
## bauen, referenziert diese eine Szene eine `BuildingData`-Resource und bezieht
## Darstellung und Kennwerte daraus.
##
## Der BuildController instanziiert `Building.tscn`, weist `data` zu und stellt
## das Gebäude ins Grid. Andere Systeme (Wirtschaft, Bevölkerung) hängen sich an
## `data_assigned` und lesen die Kennwerte aus `data`.

## Feuert, sobald `data` gesetzt und die Darstellung aufgebaut ist.
signal data_assigned(data: BuildingData)

## Feuert nach einem erfolgreichen Ausbau (HT-E16). `level` ist die neue Stufe.
signal upgraded(level: int)

## Ein Bauschritt ist abgeschlossen (Epic HT-E33): das Gebäude steht fertig da.
## Der `BuildController` stößt daraufhin die Neuberechnung der Fach-Manager an
## und gibt den Bauarbeiter wieder frei.
signal construction_finished()

# --- Bauzeit (Epic HT-E33) ---------------------------------------------------
# Kein Bauschritt ist mehr sofort fertig: ein Neubau steht erst als Baustelle da,
# ein Ausbau lässt das Gebäude stehen und hängt die Restzeit darüber. Wie lange
# ein Schritt dauert, sagt `BuildTimes`; das Gebäude führt nur die Uhr und
# stellt sie dar.

## Höhe des Baustellen-Klotzes in Welt-Einheiten. Bewusst flach: eine Baustelle
## soll die Lücke im Staat zeigen, nicht schon das fertige Haus vortäuschen.
const CONSTRUCTION_HEIGHT: float = 0.3

## Anteil der belegten Grundfläche, den der Baustellen-Klotz einnimmt.
const CONSTRUCTION_FILL: float = 0.9

## Sockelhöhe der Restzeit-Schrift über dem Boden. Über einem stehenden Gebäude
## (Ausbau) rückt sie zusätzlich über dessen Dach.
const CONSTRUCTION_LABEL_LIFT: float = 0.75

## Luft zwischen Dachkante und Restzeit-Schrift beim Ausbau.
const CONSTRUCTION_LABEL_MARGIN: float = 0.2

## Schriftgröße der Restzeit in Welt-Einheiten.
const CONSTRUCTION_LABEL_SIZE: float = 0.16

## Takt, in dem die Restzeit nachgezogen und auf Fälligkeit geprüft wird. Sie
## steht in Minuten da – eine Sekunde ist genau genug und kostet nichts.
const CONSTRUCTION_TICK_SECONDS: float = 1.0

## Dauer des kurzen „Pop"-Effekts beim Ausbau in Sekunden.
const UPGRADE_POP_SECONDS: float = 0.28

## Überzeichnung der Darstellung zu Beginn des „Pop"-Effekts (1.18 = +18 %).
const UPGRADE_POP_OVERSHOOT: float = 1.18

# --- Erscheinen und Abriss (HT-181) -----------------------------------------
# Ein Neubau ist die häufigste Handlung im Spiel und war bisher der einzige
# Moment ganz ohne Bewegung: einen Frame lang nichts, im nächsten steht ein
# Haus. Es fährt jetzt aus dem Boden hoch und federt kurz nach – dieselbe Kurve
# wie beim Ausbau-Pop, nur länger und aus der Bodenfläche heraus. Der Abriss geht
# denselben Weg zurück, kürzer und ohne Nachfedern: er soll nicht gefeiert
# werden.
#
# Alles hier ist reine Darstellung: keine Kennwerte, keine Kollision, keine
# Sperre. Ist „Reduzierte Bewegung" (HT-180) an, passiert nichts davon.

## Dauer, in der ein neu gebautes Gebäude aus dem Boden hochfährt.
const SPAWN_RISE_SECONDS: float = 0.4

## Höhe zu Beginn der Auffahrt, als Anteil der Endhöhe (0.02 = fast flach im
## Boden). Bewusst nicht 0: eine Skalierung von exakt null kippt die Normalen.
const SPAWN_RISE_START: float = 0.02

## Dauer der Abriss-Bewegung nach unten. Bewusst kürzer als die Auffahrt.
const DEMOLISH_SINK_SECONDS: float = 0.22

## Dauer der Ringwelle, die beim Erscheinen über die Kachel läuft.
const SPAWN_PULSE_SECONDS: float = 0.45

## Durchmesser der Ringwelle zu Beginn und am Ende, als Anteil der belegten
## Grundfläche. Sie darf über die Kachel hinauslaufen – nach einer halben
## Sekunde ist sie ohnehin weg.
const SPAWN_PULSE_START: float = 0.35
const SPAWN_PULSE_END: float = 1.4

## Deckkraft der Ringwelle zu Beginn; sie blendet auf 0 aus.
const SPAWN_PULSE_ALPHA: float = 0.45

## Höhe der Ringwelle über dem Boden – knapp darüber, damit sie sich mit der
## Plattform nicht um dieselbe Fläche streitet (Z-Fighting).
const SPAWN_PULSE_HEIGHT: float = 0.03

## Breite des Rings als Anteil seines Radius (0.16 = ein schmaler Reif).
const SPAWN_PULSE_THICKNESS: float = 0.16

## Farbe der Ringwelle: heller Staub, nicht das Warn-Orange der Baustelle.
const SPAWN_PULSE_COLOR: Color = Color(0.92, 0.90, 0.84)

## Kantenlänge des Platzhalter-Würfels, wenn eine BuildingData kein Mesh mitbringt.
const FALLBACK_MESH_SIZE: float = 0.8

# --- Standort-Vielfalt (HT-159) ---------------------------------------------
# Zehn gleich ausgerichtete Häuser nebeneinander sehen aus wie ein Raster, nicht
# wie ein Ort. Jede Instanz bekommt darum eine leichte, aber **deterministische**
# Abweichung: dieselbe Zelle und dieselbe Gebäude-id ergeben immer dieselbe
# Ausrichtung. Kein `randi()` – ein geladener Spielstand muss aussehen wie der
# gespeicherte, und ein Ausbau darf das Gebäude nicht umstellen.

## Größte Streuung der Skalierung (0.02 = ±2 %).
const VARIATION_SCALE: float = 0.02

## Größte Streuung der Position, als Anteil einer Zelle (0.03 = ±3 %).
const VARIATION_OFFSET: float = 0.03

# Backing-Feld für die `data`-Property (gleiches Muster wie GameState), damit der
# Setter sich nicht selbst aufruft.
var _data: BuildingData = null

@onready var _mesh_instance: MeshInstance3D = $Mesh

# Halter-Knoten (`Node3D`) für das aktuelle Level-Modell. Er sitzt im
# Building-Ursprung (= Mittelpunkt der belegten Zellen) und trägt alles, was die
# Kachel-Einpassung ausmacht: Größe (HT-155), Drehung und Versatz (HT-159). Das
# eigentliche GLB hängt als Kind darin und wird über seine Bounding-Box mittig
# ausgerichtet. `null`, solange die BuildingData kein Modell mitbringt und
# stattdessen der Platzhalter über `_mesh_instance` dargestellt wird.
var _model_instance: Node3D = null

# Backing-Feld der `origin_cell`-Property.
var _origin_cell: Vector2i = GridState.INVALID_CELL

# Halter der Bauzeit-Darstellung (Klotz und/oder Restzeit), `null` außerhalb
# eines laufenden Bauschritts.
var _construction_root: Node3D = null
var _construction_label: Label3D = null
var _construction_timer: Timer = null

# Backing-Felder der beiden Bauzeit-Properties.
var _construction_ends_at: float = 0.0
var _pending_level: int = 0


## Die zugewiesene Gebäude-Beschreibung. Neuzuweisung baut die Darstellung neu
## auf (praktisch für die Editor-Vorschau und spätere Upgrades).
var data: BuildingData:
	get:
		return _data
	set(value):
		if value == _data:
			return
		_data = value
		if is_node_ready():
			_apply_data()


## Ursprungszelle im Grid (die kleinste belegte Ecke, bei einem Mehrfeld-Gebäude
## also nicht dessen Mittelpunkt). Der `BuildController` setzt sie beim
## Platzieren und beim Laden eines Spielstands – am besten, bevor das Gebäude in
## den Baum kommt.
##
## Sie ist neben der Gebäude-id die einzige Zutat der Standort-Streuung
## (HT-159): deshalb steht ein geladener Staat wieder exakt so da wie der
## gespeicherte. Ohne gültige Zelle (Editor-Vorschau) steht das Gebäude gerade.
var origin_cell: Vector2i:
	get:
		return _origin_cell
	set(value):
		if value == _origin_cell:
			return
		_origin_cell = value
		if is_node_ready():
			# Nur neu einpassen, nicht neu aufbauen: das Modell bleibt dasselbe,
			# es steht nur woanders – `data_assigned` hat damit nichts zu tun.
			_refit()


## Fertigstellungs-Zeitpunkt des laufenden Bauschritts als Unix-Zeit (HT-E33);
## 0 bedeutet „steht fertig da". Gesetzt wird er über `begin_construction()`,
## gelesen von Spielstand und UI.
##
## Bewusst der **absolute** Zeitpunkt und nicht die Restzeit: nur so ist ein Bau
## nach einer Pause genau so weit, wie er in Echtzeit gekommen wäre – ohne dass
## der Offline-Fortschritt (HT-92) etwas nachrechnen müsste.
var construction_ends_at: float:
	get:
		return _construction_ends_at


## Stufe, auf die der laufende Bauschritt führt; 0 = Neubau (Stufe 1 entsteht
## gerade). Der Unterschied entscheidet über die Darstellung **und** über die
## Wirkung – siehe `is_operational()`.
var pending_level: int:
	get:
		return _pending_level


func _ready() -> void:
	_apply_data()
	# Ein Bauschritt, dessen Zeit längst um ist, wird sofort fertig. Genau das
	# ist der Offline-Fall (HT-92): ein Gebäude aus dem Spielstand, dessen
	# Bauzeit während der Abwesenheit verstrichen ist, steht beim Laden da.
	# Aufgeschoben, damit der `BuildController` sein Signal noch verbinden kann.
	# Ohne Animation (HT-181): dieses Gebäude ist beim Laden fertig geworden, es
	# ist nicht gerade vor den Augen des Spielers entstanden.
	if _construction_ends_at > 0.0 and not is_under_construction():
		finish_construction.call_deferred(false)


# --- Bauzeit (Epic HT-E33) ---------------------------------------------------

## Startet einen Bauschritt. `ends_at` ist der absolute Fertigstellungs-Zeitpunkt
## als Unix-Zeit, `next_level` die Stufe, auf die er führt (0 = Neubau). Das
## Gebäude zählt danach selbst herunter und meldet `construction_finished`.
##
## Ob überhaupt gebaut werden darf – Geld, Kapazität, freier Bauarbeiter –
## entscheidet der `BuildController`, bevor er hier ankommt.
func begin_construction(ends_at: float, next_level: int = 0) -> void:
	_pending_level = next_level
	_construction_ends_at = ends_at
	if is_node_ready():
		_apply_data()


## Wird an diesem Gebäude gerade gebaut (Neubau **oder** Ausbau)? Ohne gesetzten
## Zeitpunkt nein – so steht jedes fertige Gebäude einfach da.
func is_under_construction() -> bool:
	if _construction_ends_at <= 0.0:
		return false
	return Time.get_unix_time_from_system() < _construction_ends_at


## Entsteht dieses Gebäude gerade erst? Dann gibt es noch nichts zu sehen und
## nichts zu ernten – anders als beim Ausbau, bei dem es weiter dasteht.
func is_new_build() -> bool:
	return _pending_level <= 0 and is_under_construction()


## Zählt dieses Gebäude in den Kennwerten des Staates mit (Einkommen, Jobs,
## Wohnraum, Wissen, Zufriedenheit, Nachbarschaft)? Eine frische Baustelle nicht
## – das ist die eigentliche Bremse an der Bauzeit. Ein laufender **Ausbau**
## dagegen schon: das Gebäude steht ja, es wird nur größer, und seine bisherige
## Stufe liefert weiter.
##
## Die Staatskapazität hängt bewusst **nicht** hier dran: die verbraucht schon
## die Baustelle. Sonst ließe sich das Kapazitätslimit umgehen, indem man alles
## gleichzeitig anfängt.
func is_operational() -> bool:
	return not is_new_build()


## Restzeit des laufenden Bauschritts in Sekunden (0, wenn nichts läuft).
func construction_remaining_seconds() -> float:
	if _construction_ends_at <= 0.0:
		return 0.0
	return maxf(0.0, _construction_ends_at - Time.get_unix_time_from_system())


## Baufortschritt des laufenden Schritts (0..1); 1.0, wenn nichts läuft.
func construction_progress() -> float:
	if _construction_ends_at <= 0.0 or _data == null:
		return 1.0
	return SkillLedger.progress_from_remaining(
		construction_remaining_seconds(), BuildTimes.seconds_for(_data, maxi(_pending_level, 1))
	)


## Schließt den laufenden Bauschritt ab: ein Ausbau hebt jetzt die Stufe (und
## damit erst jetzt die Kennwerte), ein Neubau wird vom Bauplatz zum fertigen
## Gebäude und fährt dabei aus dem Boden hoch (HT-181).
##
## `animated` ist der einzige Unterschied zwischen „gerade fertig geworden" und
## „stand beim Laden schon fertig da": ein Bauschritt, dessen Zeit während der
## Abwesenheit verstrichen ist, wird beim Laden still abgeschlossen. Sonst
## wackelte der halbe Staat beim Start.
##
## Das Gebäude ruft das selbst, sobald seine Zeit um ist; die Uhr gehört ihm.
## Öffentlich bleibt es trotzdem, damit ein Test nicht warten muss.
func finish_construction(animated: bool = true) -> void:
	if _construction_ends_at == 0.0:
		return
	_construction_ends_at = 0.0

	var pending: int = _pending_level
	_pending_level = 0

	if not is_node_ready():
		# Ohne Baum gibt es keine Darstellung – die Stufe muss trotzdem stimmen.
		if pending > 0 and _data != null:
			_data.level = pending
		return

	if pending > 0:
		# `upgrade()` ist der vollzogene Ausbau: Stufe, Darstellung, Pop, Signal.
		upgrade(animated)
	else:
		_apply_data()
		if animated:
			play_spawn()

	construction_finished.emit()


## Baukosten dieses Gebäudes (0, wenn keine Daten gesetzt sind). Der
## BuildController nutzt den Wert für die Abriss-Erstattung.
func get_cost() -> float:
	return _data.get_cost() if _data != null else 0.0


## Baut das Gebäude eine Stufe aus (HT-E16): erhöht `data.level`, baut die
## Darstellung neu auf (ggf. größeres Modell, größere Skalierung) und spielt
## einen kurzen Effekt. Kosten, Bezahlbarkeit und Kapazität prüft der Aufrufer
## (BuildController); hier passiert nur die reine Zustandsänderung.
func upgrade(animated: bool = true) -> void:
	if _data == null:
		return
	_data.level += 1
	if is_node_ready():
		_apply_data()
		if animated:
			_play_upgrade_pop()
	upgraded.emit(_data.level)


func _apply_data() -> void:
	_clear_model()
	_clear_construction()

	if _data == null:
		_mesh_instance.mesh = null
		return

	# Ein **Neubau** hat noch kein Modell: an seiner Stelle steht die Baustelle
	# (HT-E33). Die Kennwerte gelten trotzdem als zugewiesen – das Gebäude belegt
	# seine Zellen und verbraucht seine Staatskapazität ab dem ersten Tag; was es
	# liefert, sagt `is_operational()`.
	if is_new_build():
		_apply_construction_site()
		data_assigned.emit(_data)
		return

	var model_scene := _data.model_scene_for_level()
	if model_scene != null:
		_apply_model(model_scene)
	else:
		_apply_placeholder_mesh()

	# Ein laufender **Ausbau** lässt das Gebäude stehen und hängt nur die Restzeit
	# darüber: es liefert weiter, es wird nur größer.
	if is_under_construction():
		_apply_construction_label()

	data_assigned.emit(_data)


## Baut die Darstellung aus einer Modell-Szene (z. B. `HausLvl1.glb`) auf.
## Anders als der Platzhalter bekommt das Modell KEIN `material_override` –
## seine mitgebrachten Materialien bleiben erhalten.
##
## Das GLB hängt in einem Halter-Knoten, der im Building-Ursprung sitzt und
## Größe, Drehung und Versatz trägt. Das GLB selbst wird über seine
## Gesamt-Bounding-Box ausgerichtet: horizontal mittig, Unterkante auf y = 0. So
## bleibt ein Gebäude beim Modell-Tausch durch ein Upgrade (HT-E16) an derselben
## Stelle – auch wenn die einzelnen Level-Modelle unterschiedliche Pivots
## mitbringen.
##
## Die Größe kommt seit HT-155 aus der Messung, nicht aus einer gepflegten Zahl:
## `_refit()` misst die Bounding-Box im Halter-Maßstab und passt sie an die
## Kachel an.
func _apply_model(scene: PackedScene) -> void:
	_mesh_instance.mesh = null
	_mesh_instance.transform = Transform3D.IDENTITY

	_model_instance = Node3D.new()
	_model_instance.name = "Model"
	add_child(_model_instance)

	var content := scene.instantiate() as Node3D
	content.name = "Content"
	_model_instance.add_child(content)
	center_model_content(content)

	_refit()


## Verschiebt `content` so, dass seine zusammengefasste Bounding-Box horizontal
## im Halter-Ursprung zentriert ist und mit der Unterkante auf y = 0 aufsitzt.
## Ohne sichtbare Geometrie (kein `VisualInstance3D`) bleibt es unverändert.
##
## Statisch und öffentlich, weil dieselbe Ausrichtung außerhalb eines gebauten
## Gebäudes gebraucht wird: die Platzier-Vorschau (`PlacementGhost`, HT-150) und
## die Bau-Karten-Ansicht (`BuildingThumbnail`, HT-193) müssen exakt dort und in
## exakt der Größe stehen, wo das Gebäude später steht. `content` muss dafür im
## Baum hängen (die Rechnung nutzt globale Transformationen).
static func center_model_content(content: Node3D) -> void:
	var bounds := merged_aabb(content)
	if bounds.size == Vector3.ZERO:
		return
	var center := bounds.get_center()
	content.position -= Vector3(center.x, bounds.position.y, center.z)


## Das Ersatz-Mesh eines Gebäudetyps ohne Modell-Szene: sein `mesh`, sonst ein
## Würfel. Statisch und öffentlich aus demselben Grund wie
## `center_model_content()` – Vorschau (HT-150) und Bau-Karte (HT-193) sollen
## denselben Klotz zeigen, den das gebaute Gebäude später ist, statt einen
## eigenen Sonderweg zu erfinden.
static func placeholder_mesh(data: BuildingData) -> Mesh:
	if data != null and data.mesh != null:
		return data.mesh
	var box := BoxMesh.new()
	box.size = Vector3.ONE * FALLBACK_MESH_SIZE
	return box


## Zusammengefasste Bounding-Box aller `VisualInstance3D` unter `root`, im
## lokalen Koordinatensystem von `root`. Leere `AABB` (`size == 0`), wenn es
## keine gibt. Statisch – siehe `center_model_content()`.
static func merged_aabb(root: Node3D) -> AABB:
	var to_root := root.global_transform.affine_inverse()
	var merged := AABB()
	var has_any := false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.push_back(child)
		var visual := node as VisualInstance3D
		if visual == null:
			continue
		var box := to_root * (visual.global_transform * visual.get_aabb())
		if has_any:
			merged = merged.merge(box)
		else:
			merged = box
			has_any = true
	return merged


# --- Einpassen in die Kachel (HT-155) + Standort-Vielfalt (HT-159) ----------

## Einheitlicher Skalierungsfaktor, mit dem ein Modell der Rohgröße `size`
## (Bounding-Box in Halter-Einheiten) in seine Kacheln passt: die Grundfläche
## des Modells nimmt danach `fill` der belegten Zellen ein.
##
## Es entscheidet die **engere** der beiden Kanten – ein Modell darf nie in die
## Nachbarzelle ragen, auch wenn es dadurch auf der anderen Achse Luft behält.
## Die **Höhe** geht nicht in die Rechnung ein: ein Hochhaus darf hoch sein, es
## darf nur nicht breit über seine Zellen hinauswachsen.
##
## `fine` ist der optionale Feinkorrektur-Faktor (`BuildingData.model_scale`).
## Ohne messbare Grundfläche (leeres Modell) bleibt es bei `fine` – da ist
## nichts zu normieren. Statisch und seiteneffektfrei, damit ein Test die Regel
## ohne Szene prüfen kann.
static func fit_scale(size: Vector3, footprint: Vector2i, fill: float, fine: float) -> float:
	if size.x <= 0.0 or size.z <= 0.0:
		return fine
	var available: Vector2 = Vector2(
		float(maxi(footprint.x, 1)), float(maxi(footprint.y, 1))
	) * GridState.CELL_SIZE * fill
	return minf(available.x / size.x, available.y / size.z) * fine


## Setzt Größe, Drehung und Versatz eines Modell-Halters für ein Gebäude auf
## `cell`. `size` ist die gemessene Bounding-Box im Maßstab des Halters, `lift`
## hebt einen Pivot in der Mesh-Mitte auf den Boden (0 für ein bereits
## ausgerichtetes GLB).
##
## Statisch und öffentlich, weil die Vorschau (HT-150) exakt dieselbe Rechnung
## braucht: was der Geist auf der Zelle zeigt – Größe **und** Drehung –, muss
## das gebaute Gebäude auch werden.
##
## Die Streuung bleibt immer innerhalb der Kachel: die Skalierung ist auf
## `FILL_MAX` gedeckelt (auf der Maximalstufe streut sie also nur noch nach
## unten), und der Versatz kommt nie über den tatsächlich freien Rand hinaus.
static func fit_model(
	holder: Node3D,
	size: Vector3,
	data: BuildingData,
	building_level: int,
	cell: Vector2i,
	lift: float = 0.0
) -> void:
	if holder == null or data == null:
		return

	var footprint: Vector2i = data.get_footprint()
	var varies: bool = data.allow_variation and GridState.is_valid_cell(cell)
	var seed_value: int = variation_seed(data.id, cell)

	var fill: float = BuildingData.cell_fill_for(building_level, data.effective_max_level())
	if varies:
		fill = minf(fill * variation_scale(seed_value), BuildingData.FILL_MAX)

	var factor: float = fit_scale(size, footprint, fill, data.model_scale)
	holder.scale = Vector3.ONE * factor

	var steps: int = variation_rotation_steps(seed_value, footprint) if varies else 0
	holder.rotation = Vector3(0.0, float(steps) * PI * 0.5, 0.0)

	# Freier Rand je Seite, gerechnet auf der *gedrehten* Grundfläche – eine
	# Vierteldrehung tauscht Breite und Tiefe.
	var ground: Vector2 = Vector2(size.x, size.z) * factor
	if steps % 2 == 1:
		ground = Vector2(ground.y, ground.x)
	var area: Vector2 = Vector2(float(footprint.x), float(footprint.y)) * GridState.CELL_SIZE
	var slack: Vector2 = Vector2(
		maxf((area.x - ground.x) * 0.5, 0.0), maxf((area.y - ground.y) * 0.5, 0.0)
	)

	var offset: Vector2 = Vector2.ZERO
	if varies:
		offset = (variation_offset(seed_value) * GridState.CELL_SIZE).clamp(-slack, slack)
	holder.position = Vector3(offset.x, lift * factor, offset.y)


## Deterministischer Streu-Wert eines Gebäudes: gleiche Zelle **und** gleiche
## Gebäude-id ergeben immer dieselbe Zahl. Die Ausbaustufe geht bewusst nicht
## ein – ein Ausbau soll dasselbe Gebäude bleiben, nicht ein neu gewürfeltes.
static func variation_seed(id: StringName, cell: Vector2i) -> int:
	return absi(hash("%s:%d:%d" % [id, cell.x, cell.y]))


## Vierteldrehungen (0–3) aus dem Streu-Wert. Ein **rechteckiger** Grundriss
## dreht nur um 180°: eine Vierteldrehung würde Breite und Tiefe tauschen und
## das Gebäude über seine Zellen schieben.
static func variation_rotation_steps(seed_value: int, footprint: Vector2i) -> int:
	if footprint.x != footprint.y:
		return (seed_value & 1) * 2
	return seed_value & 3


## Skalierungs-Streuung als Faktor um 1.0 (±`VARIATION_SCALE`).
static func variation_scale(seed_value: int) -> float:
	return 1.0 + _spread(seed_value >> 2) * VARIATION_SCALE


## Positions-Streuung in Zell-Anteilen (x/z), höchstens ±`VARIATION_OFFSET`.
static func variation_offset(seed_value: int) -> Vector2:
	return Vector2(_spread(seed_value >> 6), _spread(seed_value >> 12)) * VARIATION_OFFSET


## Gleichverteilter Wert in [-1, 1] aus den unteren sechs Bits einer Zahl. Jede
## Streu-Größe nimmt andere Bits desselben Werts – so hängen Drehung, Größe und
## Versatz nicht aneinander.
static func _spread(bits: int) -> float:
	return float(bits & 0x3F) / 31.5 - 1.0


## Kurzer „Pop": die aktive Darstellung startet leicht überzeichnet und federt
## per Tween auf ihre Zielgröße zurück – ein knappes Feedback beim Ausbau
## (HT-E16). Rein kosmetisch, ohne Einfluss auf Kennwerte oder Kollision.
func _play_upgrade_pop() -> void:
	var target: Node3D = _visual_root()
	if target == null or not motion_enabled():
		return
	var final_scale: Vector3 = target.scale
	target.scale = final_scale * UPGRADE_POP_OVERSHOOT
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", final_scale, UPGRADE_POP_SECONDS)


# --- Erscheinen und Abriss (HT-181) -----------------------------------------

## Lässt das Gebäude aus dem Boden hochfahren und schickt eine kurze Ringwelle
## über die Kachel. Der `BuildController` ruft das nach dem Platzieren, und ein
## fertig gewordener Neubau ruft es selbst (`finish_construction`).
##
## Bewusst öffentlich und bewusst **ohne** Zustand: wer nicht animiert haben
## will, ruft es nicht. Deshalb bleibt ein Gebäude aus dem Spielstand still – der
## Controller lässt den Aufruf beim Wiederaufbau einfach weg.
##
## Blockiert nichts: die Belegung im Grid steht längst, der Tween läuft nur über
## die Darstellung. Das nächste Gebäude lässt sich sofort setzen.
func play_spawn() -> void:
	if not motion_enabled():
		return
	_play_rise()
	_play_ground_pulse()


## Die kurze Abriss-Bewegung (HT-181) und danach das Aufräumen: die Darstellung
## sackt in den Boden, erst dann verschwindet der Knoten. Kürzer als die
## Auffahrt und ohne Nachfedern – ein Abriss ist kein Moment zum Feiern.
##
## Der Aufrufer hat die Zellen zu diesem Zeitpunkt schon freigegeben; was hier
## noch steht, ist reines Bild und hält niemanden auf. Ohne Bewegung (HT-180)
## verschwindet das Gebäude sofort.
func play_demolish() -> void:
	_clear_construction()

	var target: Node3D = _visual_root()
	if target == null or not motion_enabled():
		queue_free()
		return

	var sunk: Vector3 = Vector3(target.scale.x, target.scale.y * SPAWN_RISE_START, target.scale.z)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(target, "scale", sunk, DEMOLISH_SINK_SECONDS)
	tween.tween_callback(queue_free)


## Darf sich hier etwas bewegen? „Reduzierte Bewegung" (HT-180) ist die einzige
## Antwort darauf; ohne `Settings` (Szene ohne Autoloads) wird animiert.
## Öffentlich, damit auch der `BuildController` dieselbe Frage stellen kann,
## ohne die Einstellung ein zweites Mal auszulegen.
func motion_enabled() -> bool:
	var settings := get_node_or_null("/root/Settings") as SettingsStore
	return settings == null or not settings.get_bool(SettingsStore.KEY_REDUCE_MOTION)


## Der Knoten, der die Darstellung trägt: der Modell-Halter, sonst der
## Platzhalter-Würfel, sonst die Baustelle. Alle drei tragen ihre Größe selbst,
## also greift jede Bewegung an genau einem von ihnen an.
func _visual_root() -> Node3D:
	if _model_instance != null:
		return _model_instance
	if _mesh_instance != null and _mesh_instance.mesh != null:
		return _mesh_instance
	return _construction_root


## Die Auffahrt: die Darstellung startet flach im Boden und wächst auf ihre
## Endhöhe. `TRANS_BACK` schießt dabei kurz darüber hinaus – dasselbe Nachfedern
## wie beim Ausbau-Pop, nur über die Höhe statt über die ganze Größe.
func _play_rise() -> void:
	var target: Node3D = _visual_root()
	if target == null:
		return
	var final_scale: Vector3 = target.scale
	target.scale = Vector3(final_scale.x, final_scale.y * SPAWN_RISE_START, final_scale.z)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", final_scale, SPAWN_RISE_SECONDS)


## Die Ringwelle: ein flacher Reif, der über die belegte Grundfläche hinausläuft
## und dabei ausblendet. Er hängt am Gebäude, räumt sich selbst ab und ist nach
## einer halben Sekunde spurlos weg.
func _play_ground_pulse() -> void:
	var footprint: Vector2i = _data.get_footprint() if _data != null else Vector2i.ONE
	var span: float = float(maxi(footprint.x, footprint.y)) * GridState.CELL_SIZE

	var mesh := TorusMesh.new()
	mesh.outer_radius = 0.5
	mesh.inner_radius = 0.5 * (1.0 - SPAWN_PULSE_THICKNESS)

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(SPAWN_PULSE_COLOR, SPAWN_PULSE_ALPHA)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var ring := MeshInstance3D.new()
	ring.name = "SpawnPulse"
	ring.mesh = mesh
	ring.material_override = material
	ring.position = Vector3(0.0, SPAWN_PULSE_HEIGHT, 0.0)
	ring.scale = Vector3.ONE * span * SPAWN_PULSE_START
	add_child(ring)

	var tween := create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "scale", Vector3.ONE * span * SPAWN_PULSE_END, SPAWN_PULSE_SECONDS)
	tween.tween_property(material, "albedo_color", Color(SPAWN_PULSE_COLOR, 0.0), SPAWN_PULSE_SECONDS)
	tween.chain().tween_callback(ring.queue_free)


## Platzhalter-Darstellung: `data.mesh` (oder ein Würfel, falls keins gesetzt
## ist) in `data.mesh_color` eingefärbt. **Kein Sonderweg** bei der Größe: der
## Klotz folgt seit HT-155 derselben Kachel-Regel wie ein echtes Modell, wird
## also je Stufe voller und ragt nie in die Nachbarzelle.
func _apply_placeholder_mesh() -> void:
	var mesh: Mesh = placeholder_mesh(_data)
	_mesh_instance.mesh = mesh

	var material := StandardMaterial3D.new()
	material.albedo_color = _data.mesh_color
	material.roughness = 0.9
	_mesh_instance.material_override = material

	_refit()


## Passt die aktive Darstellung an die belegten Zellen an – Größe (HT-155),
## Drehung und Versatz (HT-159). Wird nach jedem Aufbau und nach einem Wechsel
## der `origin_cell` gerufen und rechnet dabei jedes Mal frisch: der Halter geht
## erst auf die Ausgangslage zurück, damit die Messung nicht ihre eigene
## Skalierung mitmisst.
func _refit() -> void:
	if _data == null:
		return

	if _model_instance != null:
		_model_instance.transform = Transform3D.IDENTITY
		fit_model(_model_instance, merged_aabb(_model_instance).size, _data, _data.level, _origin_cell)
		return

	if _mesh_instance != null and _mesh_instance.mesh != null:
		_mesh_instance.transform = Transform3D.IDENTITY
		var box: AABB = _mesh_instance.mesh.get_aabb()
		# Der Klotz hängt nicht in einem Halter, sein Pivot ist die Mesh-Mitte:
		# `lift` setzt ihn auf den Boden, sobald die Größe feststeht.
		fit_model(_mesh_instance, box.size, _data, _data.level, _origin_cell, -box.position.y)


# --- Darstellung der Bauzeit (Epic HT-E33) ----------------------------------

## Neubau: ein flacher Klotz über der belegten Grundfläche, darüber die Restzeit.
## Bewusst kein eigenes Modell – auf Stufe 1 gibt es noch nichts zu zeigen, und
## die Aussage ist ohnehin „hier wird gebaut, noch so lange".
func _apply_construction_site() -> void:
	_mesh_instance.mesh = null
	_mesh_instance.transform = Transform3D.IDENTITY

	_build_construction_root()

	var footprint: Vector2i = _data.get_footprint()
	var box := BoxMesh.new()
	box.size = Vector3(
		float(footprint.x) * GridState.CELL_SIZE * CONSTRUCTION_FILL,
		CONSTRUCTION_HEIGHT,
		float(footprint.y) * GridState.CELL_SIZE * CONSTRUCTION_FILL
	)

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(UiTokens.COLOR_WARNING, 0.55)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 1.0

	var site := MeshInstance3D.new()
	site.name = "Site"
	site.mesh = box
	site.material_override = material
	# Der Pivot eines BoxMesh liegt in seiner Mitte – anheben, damit die
	# Baustelle auf dem Boden aufsitzt statt halb darin zu stecken.
	site.position = Vector3(0.0, CONSTRUCTION_HEIGHT * 0.5, 0.0)
	_construction_root.add_child(site)

	_add_countdown_label(CONSTRUCTION_LABEL_LIFT)


## Ausbau: das Modell der aktuellen Stufe bleibt stehen, darüber schwebt die
## Restzeit.
func _apply_construction_label() -> void:
	_build_construction_root()
	_add_countdown_label(_model_top() + CONSTRUCTION_LABEL_MARGIN)


## Oberkante der aktuellen Darstellung in Welt-Einheiten – damit die Restzeit
## über dem Dach steht und nicht im Gebäude. Ohne messbare Darstellung bleibt es
## beim Sockel.
func _model_top() -> float:
	var target: Node3D = _model_instance if _model_instance != null else _mesh_instance
	if target == null:
		return CONSTRUCTION_LABEL_LIFT
	var bounds: AABB = merged_aabb(target)
	if bounds.size == Vector3.ZERO:
		return CONSTRUCTION_LABEL_LIFT
	return maxf(bounds.position.y + bounds.size.y, CONSTRUCTION_LABEL_LIFT)


## Halter und Sekunden-Takt der Bauzeit-Anzeige. Beides hängt am selben Knoten,
## damit `_clear_construction()` mit einem `queue_free()` aufräumt.
func _build_construction_root() -> void:
	_construction_root = Node3D.new()
	_construction_root.name = "Construction"
	add_child(_construction_root)

	_construction_timer = Timer.new()
	_construction_timer.name = "ConstructionTick"
	_construction_timer.wait_time = CONSTRUCTION_TICK_SECONDS
	_construction_timer.autostart = true
	_construction_root.add_child(_construction_timer)
	_construction_timer.timeout.connect(_on_construction_tick)


func _add_countdown_label(height: float) -> void:
	_construction_label = Label3D.new()
	_construction_label.name = "Remaining"
	_construction_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_construction_label.no_depth_test = true
	_construction_label.font_size = 100
	_construction_label.pixel_size = CONSTRUCTION_LABEL_SIZE / 100.0
	_construction_label.modulate = UiTokens.COLOR_WARNING
	_construction_label.position = Vector3(0.0, height, 0.0)
	_construction_root.add_child(_construction_label)

	_update_construction_label()


## Sekunden-Takt: die Restzeit nachziehen – und abschließen, sobald sie um ist.
## Die Uhr eines Bauschritts gehört dem Gebäude, das gebaut wird; niemand sonst
## muss sie führen.
func _on_construction_tick() -> void:
	if not is_under_construction():
		finish_construction()
		return
	_update_construction_label()


func _update_construction_label() -> void:
	if _construction_label == null:
		return
	_construction_label.text = UiFormat.duration(construction_remaining_seconds())


func _clear_construction() -> void:
	if _construction_root == null:
		return
	_construction_root.queue_free()
	_construction_root = null
	_construction_label = null
	_construction_timer = null


## Entfernt eine zuvor instanziierte Modell-Szene (z. B. bei Neuzuweisung von
## `data` in der Editor-Vorschau).
func _clear_model() -> void:
	if _model_instance != null:
		_model_instance.queue_free()
		_model_instance = null
