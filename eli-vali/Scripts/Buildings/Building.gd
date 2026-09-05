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
##
## `was_upgrade` unterscheidet den fertigen **Ausbau** vom fertigen **Neubau**
## (HT-224). Der Unterschied lässt sich am Gebäude selbst nicht mehr ablesen:
## `pending_level` ist beim Emit schon zurückgesetzt, und die Stufe sagt nichts
## darüber, ob sie gerade gestiegen ist. Wer darauf verschieden reagieren will –
## und sei es nur mit einem anderen Klang –, braucht die Angabe hier.
signal construction_finished(was_upgrade: bool)

# --- Bauzeit (Epic HT-E33) ---------------------------------------------------
# Kein Bauschritt ist mehr sofort fertig: ein Neubau steht erst als Baustelle da,
# ein Ausbau lässt das Gebäude stehen und hängt die Restzeit darüber. Wie lange
# ein Schritt dauert, sagt `BuildTimes`; das Gebäude führt nur die Uhr und
# stellt sie dar.

## Kontur der Restzeit-Schrift: eine dunkle Fassung, damit Weiß auf hellem
## Dach genauso lesbar bleibt wie auf dunklem Boden.
const CONSTRUCTION_OUTLINE_SIZE: int = 14
const CONSTRUCTION_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)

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

## Die Dauerschleife, die an einer Baustelle hängt (HT-202, Epic HT-E50).
##
## Sie hängt am **Gebäude** und nicht am Bau-Controller, weil sie aus einer
## Richtung kommen soll: eine Baustelle am anderen Ende des Staates hört man
## leiser als die vor der Nase. Und sie endet mit der Fertigstellung von selbst,
## weil sie im `Construction`-Knoten sitzt, den `_clear_construction()` abräumt –
## es gibt keine zweite Stelle, an der jemand vergessen könnte, sie zu stoppen.
const CONSTRUCTION_LOOP: StringName = &"loop_construction"

## Dauer des kurzen „Pop"-Effekts beim Ausbau in Sekunden.
const UPGRADE_POP_SECONDS: float = 0.28

## Überzeichnung der Darstellung zu Beginn des „Pop"-Effekts (1.18 = +18 %).
const UPGRADE_POP_OVERSHOOT: float = 1.18

## Kantenlänge des Platzhalter-Würfels, wenn eine BuildingData kein Mesh mitbringt.
const FALLBACK_MESH_SIZE: float = 0.8

# --- „Ich stehe hier im Weg" (HT-186) ----------------------------------------
# Wer auf eine belegte Zelle tippt, sucht das, was dort steht. Der Grund allein
# („Hier steht schon ein Haus") lässt ihn danach suchen; ein kurzes Aufleuchten
# zeigt es ihm.

## Wie lange das Aufleuchten dauert, bis es wieder abgeklungen ist.
const BLOCKED_FLASH_SECONDS: float = 0.45

## Deckkraft des Farbschleiers auf dem Höhepunkt (0 = unsichtbar, 1 = deckend).
## Ein Schleier und keine Umfärbung: das Gebäude soll erkennbar bleiben.
const BLOCKED_FLASH_ALPHA: float = 0.45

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

# Der Farbschleier des Aufleuchtens (HT-186) und die Meshes, auf denen er gerade
# liegt. Beides nur während des Effekts gesetzt.
var _blocked_overlay: StandardMaterial3D = null
var _blocked_meshes: Array[MeshInstance3D] = []
var _blocked_tween: Tween = null

# Halter der Bauzeit-Darstellung (Klotz und/oder Restzeit), `null` außerhalb
# eines laufenden Bauschritts.
var _construction_root: Node3D = null
var _construction_label: Label3D = null
var _construction_timer: Timer = null

# Backing-Felder der beiden Bauzeit-Properties.
var _construction_ends_at: float = 0.0
var _pending_level: int = 0

# Der laufende Baustellen-Klang, `null` außerhalb eines Bauschritts. Er entsteht
# erst, wenn seine Schleife fertig gerechnet ist – siehe
# `_ensure_construction_sound()`.
var _construction_sound: AudioStreamPlayer3D = null

# Ausgangs-Höhe der Darstellung, bevor sie fürs Auftauchen versenkt wird – das
# Ergebnis der Kachel-Einpassung (HT-155), auf das der Bau wieder zurückkommt.
var _rise_base_y: float = 0.0

# Höhe, aus der das Gebäude auftaucht (Welt-Einheiten). Einmal beim Aufbau
# gemessen: die Bounding-Box jedes Frame neu abzulaufen wäre für eine Zahl, die
# sich während des Baus nicht ändert, verschwendet.
var _rise_height: float = 0.0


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
	if _construction_ends_at > 0.0 and not is_under_construction():
		finish_construction.call_deferred()


# --- Bauzeit (Epic HT-E33) ---------------------------------------------------

## Startet einen Bauschritt. `ends_at` ist der absolute Fertigstellungs-Zeitpunkt
## als Unix-Zeit, `next_level` die Stufe, auf die er führt (0 = Neubau). Das
## Gebäude zählt danach selbst herunter und meldet `construction_finished`.
##
## Ob überhaupt gebaut werden darf – Geld, Kapazität, freier Bauarbeiter –
## entscheidet der `BuildController`, bevor er hier ankommt.
func begin_construction(ends_at: float, next_level: int = 0) -> void:
	# Ohne Zeitpunkt gibt es nichts zu bauen. Ein Bauschritt ohne Dauer
	# (Bauzeit 0 in den Daten) ist damit schlicht schon fertig – der Aufrufer
	# behandelt ihn wie einen abgeschlossenen, statt hier eine Uhr zu starten,
	# die im selben Atemzug abläuft.
	if ends_at <= 0.0:
		return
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


## Zieht den Fertigstellungs-Zeitpunkt um `seconds` vor (negativ: schiebt ihn
## nach hinten). Der `ConstructionManager` gleicht damit den Zeitraffer aus:
## die Bauzeit hängt an der **Echtzeit**-Uhr, damit sie auch bei geschlossenem
## Spiel läuft (HT-92) – und wäre sonst als Einzige im Spiel immun gegen
## `Engine.time_scale`.
func shift_construction(seconds: float) -> void:
	if _construction_ends_at <= 0.0:
		return
	_construction_ends_at -= seconds
	_update_construction_visual()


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
## damit erst jetzt die Kennwerte), ein Neubau wird vom Bauplatz zum Gebäude –
## beides mit demselben kurzen „Pop".
##
## Das Gebäude ruft das selbst, sobald seine Zeit um ist; die Uhr gehört ihm.
## Öffentlich bleibt es trotzdem, damit ein Test nicht warten muss.
func finish_construction() -> void:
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
		upgrade()
	else:
		_apply_data()
		_play_upgrade_pop()

	construction_finished.emit(pending > 0)


## Baukosten dieses Gebäudes (0, wenn keine Daten gesetzt sind). Der
## BuildController nutzt den Wert für die Abriss-Erstattung.
func get_cost() -> float:
	return _data.get_cost() if _data != null else 0.0


## Baut das Gebäude eine Stufe aus (HT-E16): erhöht `data.level`, baut die
## Darstellung neu auf (ggf. größeres Modell, größere Skalierung) und spielt
## einen kurzen Effekt. Kosten, Bezahlbarkeit und Kapazität prüft der Aufrufer
## (BuildController); hier passiert nur die reine Zustandsänderung.
func upgrade() -> void:
	if _data == null:
		return
	_data.level += 1
	if is_node_ready():
		_apply_data()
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
		_refresh_world_sound()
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

	_refresh_world_sound()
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
	var target: Node3D = _model_instance if _model_instance != null else _mesh_instance
	if target == null:
		return
	var final_scale: Vector3 = target.scale

	# „Reduzierte Bewegung" (HT-180/HT-226): das Gebäude steht sofort auf seiner
	# neuen Größe. Wer die Einstellung anhat, will keine Bewegung – und nicht
	# eine kürzere. Dasselbe Muster wird HT-181 für die Bau-Animation brauchen.
	if SettingsStore.motion_reduced():
		target.scale = final_scale
		return

	target.scale = final_scale * UPGRADE_POP_OVERSHOOT
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", final_scale, UPGRADE_POP_SECONDS)


# --- „Ich stehe hier im Weg" (HT-186) ----------------------------------------

## Lässt das Gebäude kurz aufleuchten – die Antwort auf einen Bau-Versuch auf
## einer Zelle, die es selbst belegt. Rein kosmetisch.
##
## Gearbeitet wird über `material_overlay` und nicht über die Materialien selbst:
## ein importiertes GLB bringt seine eigenen mit (oft mehrere, oft geteilt), und
## die umzufärben hieße, sie hinterher wieder zurückzusetzen – ein Weg, auf dem
## ein abgebrochener Effekt dauerhafte Spuren hinterlässt. Ein Overlay legt sich
## nur darüber und lässt sich rückstandsfrei wieder abnehmen.
##
## „Reduzierte Bewegung" (HT-180/HT-226) betrifft den Effekt nicht: er bewegt
## nichts, er blendet. Ein Hinweis, der nur aus Text besteht, wäre für jemanden,
## der die Einstellung anhat, gerade **weniger** auffindbar.
func flash_blocked() -> void:
	var target: Node3D = _model_instance if _model_instance != null else _mesh_instance
	if target == null:
		return

	_clear_blocked_flash()

	_blocked_meshes = collect_meshes(target)
	if _blocked_meshes.is_empty():
		return

	_blocked_overlay = StandardMaterial3D.new()
	_blocked_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blocked_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_blocked_overlay.albedo_color = Color(UiTokens.COLOR_NEGATIVE, BLOCKED_FLASH_ALPHA)
	for mesh in _blocked_meshes:
		mesh.material_overlay = _blocked_overlay

	_blocked_tween = create_tween()
	_blocked_tween.tween_property(
		_blocked_overlay, "albedo_color:a", 0.0, BLOCKED_FLASH_SECONDS
	)
	_blocked_tween.tween_callback(_finish_blocked_flash)


## Leuchtet das Gebäude gerade auf? Für Tests und Debug-Ausgaben.
func is_flashing_blocked() -> bool:
	return _blocked_overlay != null


## Bricht ein laufendes Aufleuchten ab – der Weg, auf dem ein zweiter Tipp den
## Effekt von vorn beginnen lässt.
func _clear_blocked_flash() -> void:
	if _blocked_tween != null and _blocked_tween.is_valid():
		_blocked_tween.kill()
	_finish_blocked_flash()


## Nimmt den Farbschleier wieder ab. Der Abschluss des Effekts – hier wird der
## Tween nur noch losgelassen, nie beendet: gerufen wird das auch aus seinem
## eigenen letzten Schritt.
func _finish_blocked_flash() -> void:
	_blocked_tween = null
	for mesh in _blocked_meshes:
		# Ein Ausbau mitten im Effekt tauscht das Modell aus; die alten Meshes
		# sind dann schon weg.
		if is_instance_valid(mesh):
			mesh.material_overlay = null
	_blocked_meshes.clear()
	_blocked_overlay = null


## Alle `MeshInstance3D` unter `root` (den Knoten selbst eingeschlossen). Ein
## importiertes GLB ist ein Baum aus mehreren Meshes – ein Schleier auf nur einem
## davon wäre ein halb angeleuchtetes Gebäude.
static func collect_meshes(root: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	var mesh := root as MeshInstance3D
	if mesh != null:
		found.append(mesh)
	for child in root.get_children():
		found.append_array(collect_meshes(child))
	return found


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
# Zwei Zustände, zwei Bilder – und in beiden nur so viel, wie die Frage
# beantwortet „wie lange noch?":
#
#   Neubau  – das Gebäude **wächst aus dem Boden**: es steht von Anfang an in
#             seiner fertigen Gestalt da, aber versenkt, und kommt über die
#             Bauzeit heraus. Der Fortschritt ist damit das Gebäude selbst; es
#             braucht keine zweite Fläche, die dasselbe noch einmal sagt, und
#             der Boden verdeckt sauber, was noch fehlt.
#   Ausbau  – gar keine Bewegung: das Gebäude steht ja und liefert weiter. Nur
#             die Restzeit darüber; den Balken trägt das Gebäude-Panel.
#
# Die Restzeit steht in den Farben und der Schrift der UI (`UiTokens`), damit
# Welt und Oberfläche dieselbe Sprache sprechen.

## Neubau: die fertige Darstellung, versenkt – plus die Restzeit darüber.
func _apply_construction_site() -> void:
	var model_scene := _data.model_scene_for_level()
	if model_scene != null:
		_apply_model(model_scene)
	else:
		_apply_placeholder_mesh()

	# Die Höhe, aus der das Gebäude auftaucht, steht nach dem Einpassen fest –
	# und die Ausgangslage ist die, die `fit_model()` gesetzt hat.
	var target: Node3D = _construction_target()
	_rise_base_y = target.position.y if target != null else 0.0
	_rise_height = _visual_height()

	_build_construction_root()
	_add_countdown_label(_model_top() + CONSTRUCTION_LABEL_MARGIN)

	# Das Auftauchen läuft weich mit, nicht im Sekundentakt. Das kostet einen
	# Frame-Aufruf je Baustelle – und mehr als `BuildTimes.BUILDER_COUNT` davon
	# kann es nie geben.
	set_process(true)
	_update_construction_rise()


## Ausbau: das Modell der aktuellen Stufe bleibt stehen, darüber schwebt die
## Restzeit. Kein Auftauchen – das Gebäude ist schon da, es wird nur größer.
func _apply_construction_label() -> void:
	_build_construction_root()
	_add_countdown_label(_model_top() + CONSTRUCTION_LABEL_MARGIN)


## Der Knoten, der die Darstellung trägt: der Modell-Halter, sonst der
## Platzhalter-Klotz. `null`, solange es nichts anzuzeigen gibt.
func _construction_target() -> Node3D:
	return _model_instance if _model_instance != null else _mesh_instance


## Höhe der fertigen Darstellung in **Welt**-Einheiten. `merged_aabb()` misst im
## Maßstab des Halters – die Skalierung aus der Kachel-Einpassung (HT-155) kommt
## also noch dazu.
func _visual_height() -> float:
	var target: Node3D = _construction_target()
	if target == null:
		return 0.0
	var bounds: AABB = merged_aabb(target)
	if bounds.size == Vector3.ZERO:
		return 0.0
	return maxf((bounds.position.y + bounds.size.y) * target.scale.y, 0.0)


## Wie weit das Gebäude aus dem Boden ist: bei 0 vollständig versenkt, bei 1 an
## seinem endgültigen Platz.
func _update_construction_rise() -> void:
	var target: Node3D = _construction_target()
	if target == null or not is_new_build():
		return
	var progress: float = clampf(construction_progress(), 0.0, 1.0)
	target.position.y = _rise_base_y - (1.0 - progress) * _rise_height


## Oberkante der fertigen Darstellung über dem Boden – damit die Restzeit über
## dem Dach steht und nicht im Gebäude, und zwar von Anfang an dort, wo das
## Gebäude einmal enden wird. Ohne messbare Darstellung bleibt es beim Sockel.
func _model_top() -> float:
	return maxf(_visual_height(), CONSTRUCTION_LABEL_LIFT)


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

	_ensure_construction_sound()


## Hängt den Baustellen-Klang ein, sobald seine Schleife bereitsteht (HT-202).
##
## Der `AudioDirector` rechnet eine Schleife auf einem Arbeitsfaden und liefert
## beim ersten Verlangen noch nichts. Statt darauf zu warten (und den Frame
## anzuhalten, in dem der Spieler gerade gebaut hat), versucht es der
## Sekundentakt der Baustelle einfach wieder – spätestens beim zweiten Anlauf
## steht der Klang, und das ist früh genug für eine Bauzeit in Minuten.
func _ensure_construction_sound() -> void:
	if _construction_root == null or is_instance_valid(_construction_sound):
		return
	var audio := _audio()
	if audio == null:
		return

	var loop: AmbienceData = audio.loop_data(CONSTRUCTION_LOOP)
	var stream: AudioStream = audio.request_loop(CONSTRUCTION_LOOP)
	if loop == null or stream == null:
		return

	_construction_sound = AudioDirector.make_world_player(loop, stream)
	_construction_sound.name = "SiteSound"
	_construction_root.add_child(_construction_sound)
	_construction_sound.volume_db = loop.base_volume_db
	# Versetzt starten: drei Baustellen nebeneinander sollen nicht im
	# Gleichschritt hämmern.
	_construction_sound.play(AudioDirector.loop_offset(stream.get_length(), get_instance_id()))


## Meldet dieses Gebäude als Träger einer Welt-Schleife an oder ab (HT-208).
##
## Ein Gebäude **im Bau** meldet sich ab: dort läuft die Baustelle, und beides
## gleichzeitig wäre eine Fabrik, die schon arbeitet, während sie noch entsteht.
func _refresh_world_sound() -> void:
	var audio := _audio()
	if audio == null:
		return

	var id: StringName = &"" if _data == null else _data.world_loop_id()
	if id == &"" or not is_operational() or not audio.has_loop(id):
		audio.unregister_world_loop(self)
		return
	audio.register_world_loop(self, id)


func _audio() -> AudioDirector:
	return get_node_or_null(^"/root/AudioManager") as AudioDirector


## Die Restzeit über der Baustelle: weiße Systemschrift im halbfetten Schnitt
## mit dunkler Kontur – dieselbe Schrift wie im HUD, nur in der Welt.
func _add_countdown_label(height: float) -> void:
	_construction_label = Label3D.new()
	_construction_label.name = "Remaining"
	_construction_label.font = UiTokens.system_font(UiTokens.FONT_WEIGHT_SEMIBOLD)
	_construction_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_construction_label.no_depth_test = true
	_construction_label.font_size = 100
	_construction_label.outline_size = CONSTRUCTION_OUTLINE_SIZE
	_construction_label.outline_modulate = CONSTRUCTION_OUTLINE_COLOR
	_construction_label.pixel_size = CONSTRUCTION_LABEL_SIZE / 100.0
	_construction_label.modulate = UiTokens.COLOR_TEXT
	_construction_label.position = Vector3(0.0, height, 0.0)
	_construction_root.add_child(_construction_label)

	_update_construction_visual()


## Nur für das Auftauchen einer Baustelle – sonst steht das Gebäude still und
## braucht keinen Frame.
func _process(_delta: float) -> void:
	_update_construction_rise()


## Sekunden-Takt: die Restzeit nachziehen – und abschließen, sobald die Zeit um
## ist. Die Uhr eines Bauschritts gehört dem Gebäude, das gebaut wird; niemand
## sonst muss sie führen.
func _on_construction_tick() -> void:
	if not is_under_construction():
		finish_construction()
		return
	_ensure_construction_sound()
	_update_construction_visual()


func _update_construction_visual() -> void:
	if _construction_label != null:
		_construction_label.text = UiFormat.duration(construction_remaining_seconds())
	_update_construction_rise()


func _clear_construction() -> void:
	set_process(false)
	_rise_base_y = 0.0
	_rise_height = 0.0
	# Der Klang hängt im `Construction`-Knoten und geht mit ihm; hier ist nur
	# die Referenz aufzugeben, damit sie nicht auf einen freigegebenen Knoten
	# zeigt.
	_construction_sound = null
	if _construction_root == null:
		return
	_construction_root.queue_free()
	_construction_root = null
	_construction_label = null
	_construction_timer = null


## Entfernt eine zuvor instanziierte Modell-Szene (z. B. bei Neuzuweisung von
## `data` in der Editor-Vorschau).
## Abgerissen, ersetzt oder „Neues Spiel": der Direktor soll keinen Eintrag auf
## einen Knoten behalten, den es nicht mehr gibt (HT-208).
func _exit_tree() -> void:
	var audio := _audio()
	if audio != null:
		audio.unregister_world_loop(self)


func _clear_model() -> void:
	if _model_instance != null:
		_model_instance.queue_free()
		_model_instance = null
