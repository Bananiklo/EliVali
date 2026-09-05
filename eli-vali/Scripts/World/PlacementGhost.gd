extends Node3D
class_name PlacementGhost
## Geister-Vorschau beim Platzieren (HT-150) samt Zustandsfarben (HT-151).
##
## Vor dieser Klasse hat der `BuildController` zwei flache Quads über die Zelle
## gelegt (`_hover_marker`, `_target_marker`) und das Gebäude erst **nach** dem
## Bestätigen gezeigt. Der Spieler hat also blind gebaut, obwohl die Regel-Prüfung
## längst alles wusste. Die Vorschau nimmt beides auf: sie steht als Modell in
## exakt der Größe und Position da, die das Gebäude später hat, und trägt den
## Platzier-Zustand selbst.
##
## Zwei Ausbaustufen der Information, gekoppelt an den Entdeckt-Zustand aus
## HT-193 (`GameState.is_building_discovered`):
##  - **noch nie platziert** – eine schwarze Silhouette: Grundfläche, Höhe und
##    Umriss stimmen, Farben und Details fehlen. Der erste Bau eines Typs bleibt
##    dadurch ein eigener Moment.
##  - **schon einmal platziert** – dasselbe Modell halbtransparent, nach Zustand
##    eingefärbt.
##
## Beide Zustände laufen über dasselbe `material_override` auf allen
## `MeshInstance3D` der Vorschau. Die Silhouette ist damit garantiert der echte
## Umriss des Gebäudes und keine zweite, von Hand gepflegte Darstellung.
##
## Weil an der Silhouette keine Modellfarbe zur Verfügung steht, trägt den
## Zustand vor allem der **Footprint-Rahmen** unter der Vorschau (HT-151) – plus
## ein kleines Symbol (Schloss / Münze / Kapazität) für den Sperr-Grund, damit
## der Zustand nicht allein an der Farbe hängt (Farbfehlsichtigkeit).
##
## Die Vorschau hat nie Kollision, belegt nie eine Zelle und steht nie im Grid –
## sie ist reine Darstellung. Die Regeln kennt weiterhin nur der
## `BuildController`; hier kommt der fertige Zustandsschlüssel an.

# --- Aussehen (alles ohne Code-Änderung nachjustierbar) --------------------

## Deckkraft des halbtransparenten Modells (entdeckter Gebäudetyp).
@export_range(0.05, 1.0, 0.01) var ghost_alpha: float = 0.35

## Farbe der Silhouette eines noch nie platzierten Gebäudetyps (HT-193).
@export var silhouette_color: Color = Color(0.0, 0.0, 0.0)

## Deckkraft der Silhouette. Etwas kräftiger als das eingefärbte Modell – der
## Umriss ist hier die ganze Aussage.
@export_range(0.05, 1.0, 0.01) var silhouette_alpha: float = 0.62

## Wie stark der Platzier-Zustand das entdeckte Modell einfärbt: 0 = neutrales
## Weiß (Zustand nur am Rahmen), 1 = volle Zustandsfarbe.
@export_range(0.0, 1.0, 0.01) var state_tint_strength: float = 1.0

## Deckkraft der Füllfläche des Footprint-Rahmens.
@export_range(0.0, 1.0, 0.01) var frame_fill_alpha: float = 0.22

## Deckkraft der Rahmenkante.
@export_range(0.0, 1.0, 0.01) var frame_border_alpha: float = 0.95

## Breite der Rahmenkante in Welt-Einheiten (eine Zelle ist `CELL_SIZE` groß).
@export_range(0.01, 0.5, 0.01) var frame_border_width: float = 0.09

## Höhe des Zustands-Symbols über dem Boden.
@export_range(0.0, 4.0, 0.05) var status_icon_height: float = 1.15

## Kantenlänge des Zustands-Symbols in Welt-Einheiten.
@export_range(0.1, 2.0, 0.05) var status_icon_size: float = 0.5

# Höhenversatz des Rahmens über dem Boden gegen Z-Fighting. Die Kante liegt
# minimal höher als die Füllfläche.
const FILL_LIFT: float = 0.02
const BORDER_LIFT: float = 0.025


## Zustandsfarbe für einen `BuildController.PLACEMENT_*`-Schlüssel. Statisch und
## seiteneffektfrei, damit die Zuordnung ohne Szenenbaum prüfbar bleibt: „geht"
## ist die Akzentfarbe, ein fehlendes Ziel bleibt neutral, alles andere warnt.
## Belegt und gesperrt sind harte Nein (Negativfarbe), fehlendes Geld und
## fehlende Kapazität lösen sich von selbst (Warnfarbe).
static func color_for_status(status: StringName) -> Color:
	match status:
		BuildController.PLACEMENT_OK:
			return UiTokens.COLOR_ACCENT
		BuildController.PLACEMENT_OCCUPIED, BuildController.PLACEMENT_LOCKED, 		BuildController.PLACEMENT_BUILT, BuildController.PLACEMENT_LOCKED_LAND:
			return UiTokens.COLOR_NEGATIVE
		BuildController.PLACEMENT_NO_MONEY, BuildController.PLACEMENT_NO_CAPACITY, 		BuildController.PLACEMENT_NO_BUILDER:
			return UiTokens.COLOR_WARNING
		_:
			return UiTokens.COLOR_TEXT_MUTED


## Icon-Schlüssel für den Sperr-Grund (`UiBuild.icon_texture`). Leer, wenn es
## nichts zu erklären gibt (bereit oder noch keine Zelle gewählt) – dann bleibt
## das Symbol aus, statt eine Selbstverständlichkeit zu behaupten.
static func icon_for_status(status: StringName) -> StringName:
	match status:
		BuildController.PLACEMENT_OCCUPIED:
			return &"close"
		BuildController.PLACEMENT_LOCKED, BuildController.PLACEMENT_LOCKED_LAND:
			return &"lock"
		BuildController.PLACEMENT_NO_MONEY:
			return &"money"
		BuildController.PLACEMENT_NO_CAPACITY:
			return &"state_capacity"
		BuildController.PLACEMENT_BUILT:
			# Kein Schloss: es fehlt nichts, es ist schon da (HT-129).
			return &"check"
		BuildController.PLACEMENT_NO_BUILDER:
			return &"builder"
		_:
			return &""


var _data: BuildingData = null
var _discovered: bool = false
var _status: StringName = BuildController.PLACEMENT_NO_TARGET
var _footprint: Vector2i = Vector2i.ONE

# Zelle, auf der die Vorschau gerade steht. Sie geht in die Standort-Streuung
# ein (HT-159), also muss ein Zellwechsel das Modell neu einpassen.
var _cell: Vector2i = GridState.INVALID_CELL

# Halter des Modells: sitzt im Zell- bzw. Bereichsmittelpunkt und trägt Größe,
# Drehung und Versatz – über dieselbe Rechnung wie ein gebautes Gebäude
# (`Building.fit_model`), damit die Vorschau nicht neben oder anders als das
# spätere Gebäude landet.
var _model_holder: Node3D = null

# Gemeinsames Material aller `MeshInstance3D` der Vorschau. Ein einziges
# Material für Silhouette UND eingefärbtes Modell: der Zustandswechsel ist damit
# ein Farbwechsel, kein Neuaufbau.
var _ghost_material: StandardMaterial3D

var _frame_root: Node3D
var _frame_fill: MeshInstance3D
var _frame_fill_material: StandardMaterial3D
var _frame_border_material: StandardMaterial3D
var _frame_borders: Array[MeshInstance3D] = []
var _status_icon: Sprite3D


func _ready() -> void:
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Der Umriss soll auch dann lesbar bleiben, wenn die Vorschau ein stehendes
	# Gebäude schneidet – deshalb keine Rückseiten-Aussortierung.
	_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Vor dem Rahmen: `_resize_frame()` setzt auch die Höhe des Symbols.
	_status_icon = Sprite3D.new()
	_status_icon.name = "StatusIcon"
	_status_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_icon.no_depth_test = true
	_status_icon.shaded = false
	_status_icon.visible = false
	add_child(_status_icon)

	_build_frame()

	visible = false


# --- Öffentliche API (nur der BuildController ruft das) ---------------------

## Stellt die Vorschau auf einen Gebäudetyp um. `discovered` entscheidet über
## Silhouette (HT-193) oder eingefärbtes Modell; `footprint` ist der Grundriss in
## Zellen. `null` räumt die Vorschau ab.
##
## Ein Wechsel baut das Modell in einem Rutsch aus und wieder auf – das alte
## Modell verschwindet erst, wenn das neue steht, damit der Kartenwechsel nicht
## flackert.
func set_building(data: BuildingData, discovered: bool, footprint: Vector2i = Vector2i.ONE) -> void:
	if data == _data and discovered == _discovered and footprint == _footprint:
		return

	_data = data
	_discovered = discovered
	_footprint = footprint

	if data == null:
		clear()
		return

	_rebuild_model()
	_resize_frame()
	_apply_status_colors()


## Setzt die Vorschau auf eine Zelle (Hover oder gewählte Zielzelle) und zeigt
## sie. Eine ungültige Zelle blendet sie aus – außerhalb des Grids gibt es
## nichts vorzuschauen.
##
## Der Zellwechsel passt das Modell neu ein: die Standort-Streuung (HT-159)
## hängt an der Zelle, und die Vorschau soll die Drehung zeigen, die das
## Gebäude hier tatsächlich bekäme – nicht irgendeine.
func set_cell(cell: Vector2i) -> void:
	if _data == null or not GridState.is_valid_cell(cell):
		visible = false
		return
	global_position = GridState.area_to_world(cell, _footprint)
	if cell != _cell:
		_cell = cell
		_fit_model()
	visible = true


## Blendet die Vorschau aus, ohne das Modell wegzuwerfen (der Zeiger hat nur
## gerade das Grid verlassen).
func hide_ghost() -> void:
	visible = false


## Räumt die Vorschau vollständig ab (Ende des Platzier-Modus).
func clear() -> void:
	_data = null
	_clear_model()
	visible = false


## Übernimmt den Platzier-Zustand des `BuildController` (`PLACEMENT_*`): Modell
## und Rahmen färben sich um, das Sperr-Symbol wechselt. Kein Neuaufbau – der
## Zustand kann sich ohne Zutun des Spielers ändern (ein Einnahmen-Tick macht
## das Gebäude bezahlbar), und das soll man einfach sehen.
func set_status(status: StringName) -> void:
	if status == _status:
		return
	_status = status
	_apply_status_colors()


## Der aktuell gezeigte Gebäudetyp (`null`, wenn die Vorschau leer ist).
func get_data() -> BuildingData:
	return _data


## Zeigt die Vorschau gerade eine Silhouette (Gebäudetyp noch nie platziert)?
func is_silhouette() -> bool:
	return not _discovered


# --- Modell ----------------------------------------------------------------

func _rebuild_model() -> void:
	var previous: Node3D = _model_holder

	_model_holder = Node3D.new()
	_model_holder.name = "GhostModel"
	add_child(_model_holder)

	var scene: PackedScene = _data.model_scene_for(1)
	if scene != null:
		var content := scene.instantiate() as Node3D
		content.name = "Content"
		_model_holder.add_child(content)
		Building.center_model_content(content)
	else:
		_model_holder.add_child(_build_placeholder())

	_strip_collision(_model_holder)
	_apply_ghost_material(_model_holder)
	_fit_model()

	# Erst jetzt das alte Modell abräumen: so steht in keinem Frame gar nichts da.
	if previous != null:
		previous.queue_free()


## Passt die Vorschau in die Kachel ein – über **dieselbe** Rechnung wie das
## gebaute Gebäude (`Building.fit_model`, HT-155/HT-159). Gebaut wird immer auf
## Stufe 1, die Vorschau zeigt also den kleinsten Füllgrad; die Drehung ist
## dagegen schon die endgültige, sie hängt nur an Zelle und Gebäude-id.
func _fit_model() -> void:
	if _model_holder == null or _data == null:
		return
	_model_holder.transform = Transform3D.IDENTITY
	Building.fit_model(_model_holder, Building.merged_aabb(_model_holder).size, _data, 1, _cell)


## Platzhalter-Vorschau für Gebäudetypen ohne Modell – dasselbe Mesh, das
## `Building._apply_placeholder_mesh()` aufstellt, damit es keinen Sonderweg gibt.
## Die Größe setzt anschließend `_fit_model()`, wieder ohne eigenen Weg.
func _build_placeholder() -> MeshInstance3D:
	var mesh: Mesh = Building.placeholder_mesh(_data)
	var instance := MeshInstance3D.new()
	instance.name = "Content"
	instance.mesh = mesh
	var local_aabb := mesh.get_aabb()
	instance.position = Vector3(0.0, -local_aabb.position.y, 0.0)
	return instance


## Entfernt alles, was die Vorschau zu einem echten Gebäude machen würde:
## Kollisionskörper und Bereiche. Ein Geist darf weder Raycasts abfangen (sonst
## verdeckt er die Zelle, auf die er zeigt) noch Physik anfassen.
func _strip_collision(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.push_back(child)
		if node is CollisionObject3D or node is CollisionShape3D:
			node.queue_free()


## Legt das gemeinsame Geister-Material über jedes Mesh der Vorschau und nimmt
## ihm den Schattenwurf – ein Schatten würde behaupten, da stünde schon etwas.
func _apply_ghost_material(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.push_back(child)
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null:
			continue
		mesh_instance.material_override = _ghost_material
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _clear_model() -> void:
	if _model_holder != null:
		_model_holder.queue_free()
		_model_holder = null


# --- Footprint-Rahmen (HT-151) ---------------------------------------------
# Eine Füllfläche plus vier schmale Kanten – zusammen decken sie die **volle**
# Grundfläche ab, auch bei einem mehrfeldigen Gebäude. Vier Quads statt eines
# Shaders, weil der Rahmen damit ohne Sonderrendering im Mobile-Renderer
# funktioniert.

func _build_frame() -> void:
	_frame_root = Node3D.new()
	_frame_root.name = "Footprint"
	add_child(_frame_root)

	_frame_fill_material = _make_flat_material()
	_frame_border_material = _make_flat_material()

	_frame_fill = MeshInstance3D.new()
	_frame_fill.name = "Fill"
	_frame_fill.mesh = PlaneMesh.new()
	_frame_fill.material_override = _frame_fill_material
	_frame_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frame_fill.position = Vector3.UP * FILL_LIFT
	_frame_root.add_child(_frame_fill)

	for i in 4:
		var border := MeshInstance3D.new()
		border.name = "Border%d" % i
		border.mesh = PlaneMesh.new()
		border.material_override = _frame_border_material
		border.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		border.position = Vector3.UP * BORDER_LIFT
		_frame_root.add_child(border)
		_frame_borders.append(border)

	_resize_frame()


## Passt Füllfläche und Kanten an den Grundriss an (1×1 oder 2×2 beim Rathaus).
func _resize_frame() -> void:
	if _frame_fill == null:
		return

	var extent := Vector2(_footprint.x, _footprint.y) * GridState.CELL_SIZE
	var half := extent * 0.5
	var width: float = frame_border_width

	(_frame_fill.mesh as PlaneMesh).size = extent

	# Nord- und Südkante über die volle Breite, Ost- und Westkante dazwischen –
	# so überlappen sich die Ecken nicht sichtbar.
	var specs: Array = [
		[Vector2(extent.x, width), Vector3(0.0, 0.0, -half.y + width * 0.5)],
		[Vector2(extent.x, width), Vector3(0.0, 0.0, half.y - width * 0.5)],
		[Vector2(width, extent.y - width * 2.0), Vector3(-half.x + width * 0.5, 0.0, 0.0)],
		[Vector2(width, extent.y - width * 2.0), Vector3(half.x - width * 0.5, 0.0, 0.0)],
	]
	for i in _frame_borders.size():
		var border: MeshInstance3D = _frame_borders[i]
		(border.mesh as PlaneMesh).size = specs[i][0]
		border.position = (specs[i][1] as Vector3) + Vector3.UP * BORDER_LIFT

	_status_icon.position = Vector3.UP * status_icon_height


func _make_flat_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


# --- Zustandsfarben (HT-151) ------------------------------------------------

func _apply_status_colors() -> void:
	var color: Color = color_for_status(_status)

	if _ghost_material != null:
		if _discovered:
			# Halbtransparentes Modell, nach Zustand eingefärbt.
			_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			var tint: Color = Color.WHITE.lerp(color, state_tint_strength)
			tint.a = ghost_alpha
			_ghost_material.albedo_color = tint
		else:
			# Silhouette: der Zustand steht am Rahmen, das Modell bleibt schwarz.
			_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var flat: Color = silhouette_color
			flat.a = silhouette_alpha
			_ghost_material.albedo_color = flat

	if _frame_fill_material != null:
		_frame_fill_material.albedo_color = Color(color, frame_fill_alpha)
	if _frame_border_material != null:
		_frame_border_material.albedo_color = Color(color, frame_border_alpha)

	_apply_status_icon(color)


## Kleines Symbol über der Vorschau für den Sperr-Grund. Zusätzlich zur Farbe,
## nicht statt ihr: wer Rot und Grün nicht unterscheiden kann, liest hier
## Schloss, Münze oder Kapazität.
func _apply_status_icon(color: Color) -> void:
	if _status_icon == null:
		return

	var icon_id: StringName = icon_for_status(_status)
	if icon_id.is_empty():
		_status_icon.visible = false
		return

	var texture: Texture2D = UiBuild.icon_texture(icon_id)
	_status_icon.texture = texture
	_status_icon.visible = texture != null
	_status_icon.modulate = color
	if texture != null and texture.get_height() > 0:
		# Auf eine feste Welt-Kantenlänge normieren, damit alle Symbole gleich
		# groß erscheinen, egal wie das SVG importiert wurde.
		_status_icon.pixel_size = status_icon_size / float(texture.get_height())
