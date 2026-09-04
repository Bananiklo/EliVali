extends RefCounted
class_name BuildingThumbnail
## Kleine 3D-Ansicht eines Gebäudes für die Oberfläche (HT-193).
##
## Die Bau-Karten haben bisher ein flaches monochromes SVG gezeigt. Das Symbol
## sagt „Wohnen", aber nicht, **was** man da baut – obwohl für jedes Gebäude
## sechs eigene Modelle im Projekt liegen. Diese Klasse rendert das Stufe-1-Modell
## einmalig in eine `ImageTexture`, die sich danach wie jedes andere Icon
## verhält: kein Dauer-Render je Karte, keine zusätzliche Last beim Öffnen der
## Bau-Leiste (wichtig fürs Handy, HT-170).
##
## Zwei Zustände, beide aus demselben Render-Durchgang:
##  - **entdeckt** – das Modell mit seinen eigenen Materialien.
##    Ein Gebäudetyp ohne Modell-Szene zeigt sein Ersatz-Mesh – dasselbe, das
##    auch in der Welt stünde. Kein Sonderweg zurück zum flachen Symbol.
##  - **noch nie platziert** – derselbe Durchgang mit einem unbeleuchteten
##    schwarzen `material_override`. Der Umriss ist dadurch garantiert die echte
##    Silhouette des Gebäudes und keine zweite, von Hand gepflegte Grafik.
##
## Alle Ansichten teilen sich Blickwinkel, Beleuchtung und Normierung: das Modell
## wird über seine Bounding-Box (`Building.merged_aabb`) auf die Bildfläche
## normiert, damit ein flaches Haus und ein hohes Bürogebäude gleich gut sitzen.
## Die Leiste wirkt dadurch wie ein Satz, nicht wie fünf Screenshots.
##
## Rein statisch: es gibt nichts zu instanziieren, nur einen Cache und einen
## Render-Aufruf.

## Kantenlänge der gerenderten Textur in Pixeln. Großzügig gegenüber der
## Anzeigegröße, damit die Ansicht auch auf einem hochauflösenden Handy scharf
## bleibt.
const TEXTURE_SIZE: int = 192

## Blickrichtung auf das Modell (leicht erhöhter Dreiviertel-Blick). Für alle
## Karten identisch – daran hängt, dass die Leiste wie ein Satz wirkt.
const VIEW_DIRECTION: Vector3 = Vector3(1.0, 0.85, 1.0)

## Luft zwischen Modell und Bildrand: 1.0 = die Bounding-Box füllt die Fläche
## exakt aus, 1.25 = 25 % Rand. Ohne diesen Rand berührt das höchste Gebäude die
## Kante und wirkt abgeschnitten.
const FRAME_PADDING: float = 1.3

## Ambiente Aufhellung im eigenen Render-Raum, damit die Schattenseite des
## Modells nicht schwarz absäuft.
const AMBIENT_ENERGY: float = 0.55

## Lichtstärke des gerichteten Lichts.
const LIGHT_ENERGY: float = 1.6

# Fertige Ansichten: schlüssel (String) -> ImageTexture. Statisch, also über alle
# Karten und alle Neuaufbauten der Bau-Leiste hinweg gültig – gerendert wird je
# Gebäudetyp und Zustand genau einmal pro Spielstart.
static var _cache: Dictionary = {}

# Läuft für diesen Schlüssel gerade ein Render? Verhindert, dass fünf Karten
# gleichzeitig denselben Viewport aufmachen.
static var _pending: Dictionary = {}


## Cache-Schlüssel einer Ansicht. Silhouette und volle Ansicht sind zwei
## verschiedene Bilder desselben Gebäudes.
static func cache_key(id: StringName, silhouette: bool) -> String:
	return "%s|%s" % [id, "silhouette" if silhouette else "full"]


## Die schon gerenderte Ansicht oder `null`. Für Aufrufer, die nicht warten
## wollen (erster Aufbau der Karte).
static func get_cached(id: StringName, silhouette: bool) -> Texture2D:
	return _cache.get(cache_key(id, silhouette)) as Texture2D


## Leert den Cache. Nur für Tests und den Fall, dass sich Modelle zur Laufzeit
## ändern.
static func clear_cache() -> void:
	_cache.clear()
	_pending.clear()


## Gibt es überhaupt einen Renderer, der ein Bild liefern könnte? Unter
## `--headless` (Tests, Server-Builds) nicht – dort wird gar nicht erst ein
## `SubViewport` aufgemacht, sondern sofort auf das flache Icon zurückgefallen.
##
## Das ist nicht nur eine Optimierung: ein Render, auf dessen Frame gewartet wird,
## während der Baum schon herunterfährt, ist ein halb abgebauter Viewport im
## Shutdown. Wer nichts rendern kann, fängt lieber nicht an.
static func can_render() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null


## Rendert die Ansicht (oder liefert sie aus dem Cache) und gibt sie zurück.
##
## `host` ist ein Knoten im Baum, unter dem der `SubViewport` kurzzeitig hängt –
## in der Regel die Bau-Karte selbst. Die Funktion wartet auf den Render-Frame,
## ist also eine Koroutine: `var texture: Texture2D = await BuildingThumbnail.render(card, data, false)`.
##
## `null` kommt zurück, wenn der Gebäudetyp kein Modell mitbringt oder die
## Umgebung gar nicht rendert (`--headless`, Tests). Die Aufrufer fallen dann auf
## das flache Icon zurück – die Oberfläche bleibt in jedem Fall benutzbar.
static func render(host: Node, data: BuildingData, silhouette: bool) -> Texture2D:
	if data == null or host == null or not host.is_inside_tree():
		return null

	var key: String = cache_key(data.id, silhouette)
	if _cache.has(key):
		return _cache[key] as Texture2D
	if _pending.has(key) or not can_render():
		return null

	_pending[key] = true
	var texture: Texture2D = await _render_uncached(host, data, silhouette)
	_pending.erase(key)

	if texture != null:
		_cache[key] = texture
	return texture


static func _render_uncached(host: Node, data: BuildingData, silhouette: bool) -> Texture2D:
	# Eigene Welt: das Modell steht sonst mitten im Staat und wird von dessen
	# Licht, Nebel und Kamera erwischt.
	var viewport := SubViewport.new()
	viewport.size = Vector2i(TEXTURE_SIZE, TEXTURE_SIZE)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.world_3d = World3D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	host.add_child(viewport)

	var model: Node3D = _instantiate_model(data)
	viewport.add_child(model)

	var bounds: AABB = Building.merged_aabb(model)
	# Modellmittelpunkt in den Ursprung, damit die Kamera-Rechnung unten für
	# jedes Gebäude dieselbe ist.
	if bounds.size != Vector3.ZERO:
		model.position -= bounds.get_center()

	if silhouette:
		_apply_silhouette(model)

	viewport.add_child(_make_light())
	viewport.add_child(_make_environment())
	viewport.add_child(_make_camera(bounds))

	# Zwei Wartepunkte: der erste lässt den Baum den neuen Viewport übernehmen,
	# der zweite wartet, bis dessen einmaliger Render wirklich durch ist.
	await host.get_tree().process_frame
	await RenderingServer.frame_post_draw

	# Zwischen den Wartepunkten kann alles passiert sein – ein Szenenwechsel, das
	# Ende des Spiels. Auf einem schon abgeräumten Viewport darf hier nichts mehr
	# passieren.
	if not is_instance_valid(viewport) or not viewport.is_inside_tree():
		return null

	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()

	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


## Das darzustellende Modell: die Stufe-1-Szene, sonst – genau wie im gebauten
## Gebäude – das Ersatz-Mesh. Ein Gebäudetyp ohne Modell bekommt dadurch dieselbe
## Ansicht wie in der Welt und nicht als einziger ein flaches Symbol.
static func _instantiate_model(data: BuildingData) -> Node3D:
	var scene: PackedScene = data.model_scene_for(1)
	if scene != null:
		return scene.instantiate() as Node3D

	var instance := MeshInstance3D.new()
	instance.mesh = Building.placeholder_mesh(data)
	var material := StandardMaterial3D.new()
	material.albedo_color = data.mesh_color
	material.roughness = 0.9
	instance.material_override = material
	return instance


static func _make_camera(bounds: AABB) -> Camera3D:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# Orthogonal und über die längste Kante normiert: ein flaches Haus und ein
	# hohes Bürogebäude bekommen dieselbe Bildfläche, keins berührt den Rand.
	var extent: float = maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if extent <= 0.0:
		extent = 1.0
	camera.size = extent * FRAME_PADDING
	var distance: float = extent * 4.0
	camera.position = VIEW_DIRECTION.normalized() * distance
	camera.near = 0.01
	camera.far = distance * 4.0
	camera.look_at_from_position(camera.position, Vector3.ZERO, Vector3.UP)
	return camera


static func _make_light() -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.light_energy = LIGHT_ENERGY
	light.shadow_enabled = false
	light.rotation_degrees = Vector3(-45.0, -35.0, 0.0)
	return light


## Neutrale Aufhellung ohne Himmel: der Hintergrund bleibt durchsichtig, damit
## die Ansicht wie ein Icon auf der Glasfläche der Karte sitzt.
static func _make_environment() -> WorldEnvironment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(1.0, 1.0, 1.0)
	environment.ambient_light_energy = AMBIENT_ENERGY

	var node := WorldEnvironment.new()
	node.environment = environment
	return node


## Unbeleuchtetes schwarzes Material für den Silhouetten-Durchgang. Öffentlich,
## weil die Platzier-Vorschau (HT-150) denselben Gedanken benutzt: der Umriss ist
## das Modell selbst, nur ohne Farbe.
static func silhouette_material(color: Color = Color(0.0, 0.0, 0.0)) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


## Legt das Silhouetten-Material über jedes Mesh unter `root`. Ein einziges
## Material für alle Meshes: die Silhouette ist eine Fläche, keine Sammlung
## einzeln eingefärbter Teile.
static func _apply_silhouette(root: Node) -> void:
	var material: StandardMaterial3D = silhouette_material()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.push_back(child)
		var mesh_instance := node as MeshInstance3D
		if mesh_instance != null:
			mesh_instance.material_override = material
