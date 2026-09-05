extends CanvasLayer
class_name CelebrationLayer
## Kurzer Vollbild-Akzent für die großen Momente (HT-149, Epic HT-E38).
##
## Als Autoload registriert (Name "Celebration"), damit jedes Fach-System einen
## Meilenstein melden kann, ohne die UI zu kennen: `Celebration.celebrate(
## CelebrationLayer.KIND_STATE_LEVEL)`.
##
## Der Unterschied zur Benachrichtigung (`Toast`) ist der Rang. Ein Toast sagt,
## **was** passiert ist – er trägt den Namen der Stufe, den Erfolg, den Bonus.
## Diese Schicht sagt nur, **dass** etwas Großes passiert ist, und zwar bevor
## man den Text gelesen hat. Beides zusammen ergibt den Moment; die Karte bleibt
## deshalb sichtbar und wird von der Zelebrierung nie verdeckt.
##
## Gestaltung nach Style-Guide: kein Konfetti-Regen, sondern ein Lichtsaum am
## Bildschirmrand und eine Handvoll aufsteigender Funken. Der Effekt
##  - **blockiert nichts**: er nimmt keine Eingaben an, das Spiel läuft weiter,
##  - **ist überspringbar**: die nächste Berührung räumt ihn sofort weg,
##  - **weicht zurück**, wenn „reduzierte Bewegung" (HT-153) an ist.

## Ein Staatslevel-Aufstieg (HT-E15) – der häufigste der drei Momente.
const KIND_STATE_LEVEL: StringName = &"state_level"

## Ein fertiggestelltes Großprojekt (HT-E33) – der seltenste und größte.
const KIND_WONDER: StringName = &"wonder"

## Eine überschrittene Bevölkerungsschwelle (HT-149).
const KIND_POPULATION: StringName = &"population"

## Aussehen je Ereignis-Typ. Alles, was den Rang eines Moments ausmacht, steht
## in dieser Tabelle und nicht im Code darunter: Farbe, Helligkeit des Saums,
## Dauer und Zahl der Funken. Ein neuer Meilenstein braucht hier eine Zeile –
## und sonst nichts.
##
## Die Farben kommen aus den `UiTokens`: Staatslevel im Akzent (dieselbe Farbe,
## in der die Stufe im HUD steht), Großprojekt im Lila des Staats-Astes,
## Bevölkerung im Türkis des Bevölkerungs-Astes. So gehört jeder Moment sichtbar
## zu der Säule, aus der er kommt.
const KINDS: Dictionary = {
	KIND_STATE_LEVEL: {
		"color": UiTokens.COLOR_ACCENT, "alpha": 0.20, "seconds": 0.9, "sparks": 40,
	},
	KIND_WONDER: {
		"color": UiTokens.COLOR_BRANCH_STATE, "alpha": 0.26, "seconds": 1.3, "sparks": 64,
	},
	KIND_POPULATION: {
		"color": UiTokens.COLOR_BRANCH_POPULATION, "alpha": 0.15, "seconds": 0.7, "sparks": 28,
	},
}

## Ebene: über HUD (10), Panels (11), Modals (20) und Skill-Tree (50), aber
## unter dem Benachrichtigungs-Zentrum (100). Die Karte mit dem Namen der Stufe
## muss lesbar bleiben, während es um sie herum leuchtet.
const LAYER: int = 90

## Anteil der Dauer, den der Lichtsaum zum Aufblenden braucht. Der Rest ist das
## deutlich langsamere Abklingen – ein Blitz kommt schnell und geht langsam.
const RISE_RATIO: float = 0.18

## Weg der Funken nach oben, als Anteil der Bildschirmhöhe.
const SPARK_TRAVEL_RATIO: float = 0.55

## Kantenlänge eines Funkens in Pixeln.
const SPARK_SIZE: float = 3.0

## Bei „reduzierter Bewegung": nur ein sehr kurzer, schwacher Saum, keine Funken.
const REDUCED_ALPHA_RATIO: float = 0.5

var _root: Control
var _glow: TextureRect
var _sparks: CPUParticles2D
var _tween: Tween = null


func _ready() -> void:
	layer = LAYER
	# Auch im Pause-Menü darf ein laufender Effekt sauber auslaufen, statt
	# eingefroren stehen zu bleiben.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = UiBuild.overlay_root()
	add_child(_root)

	_glow = _build_glow()
	_root.add_child(_glow)

	_sparks = _build_sparks()
	_root.add_child(_sparks)


## Feiert einen Meilenstein. Ein unbekannter Schlüssel meldet eine Warnung und
## tut nichts – ein fehlender Effekt darf nie ein Ereignis verschlucken.
func celebrate(kind: StringName) -> void:
	if not KINDS.has(kind):
		push_warning("Celebration: unbekannter Meilenstein-Typ '%s'." % kind)
		return
	if _root == null:
		return

	var spec: Dictionary = KINDS[kind]
	var color: Color = spec["color"]
	var reduced: bool = _reduce_motion()

	var peak: float = float(spec["alpha"])
	var seconds: float = float(spec["seconds"])
	if reduced:
		peak *= REDUCED_ALPHA_RATIO
		seconds = UiTokens.ANIM_MED

	_glow.modulate = Color(color, 0.0)
	_glow.visible = true

	if not reduced:
		_emit_sparks(color, int(spec["sparks"]))

	_stop_tween()
	_tween = create_tween()
	_tween.tween_property(_glow, "modulate:a", peak, seconds * RISE_RATIO)
	_tween.tween_property(_glow, "modulate:a", 0.0, seconds * (1.0 - RISE_RATIO))
	_tween.tween_callback(_finish)


## Läuft gerade eine Zelebrierung? Für Tests und für Aufrufer, die zwei
## Ereignisse im selben Moment nicht übereinanderlegen wollen.
func is_active() -> bool:
	return _tween != null and _tween.is_valid()


# --- Aufbau ----------------------------------------------------------------

## Der Lichtsaum: ein bildschirmfüllender radialer Verlauf, der in der Mitte
## vollständig durchsichtig ist und erst zum Rand hin Farbe annimmt. Dadurch
## bleibt der Staat frei im Blick – es leuchtet um ihn herum, nicht über ihm.
func _build_glow() -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1),
	])

	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256

	var rect := TextureRect.new()
	rect.name = "Glow"
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Der Saum ist reine Optik und fängt niemals einen Klick ab.
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.visible = false
	return rect


## Die Funken: ein einmaliger Schwarm vom unteren Bildschirmrand nach oben.
## `CPUParticles2D` statt der GPU-Variante, weil der Effekt winzig ist und auf
## dem Handy (HT-E42) kein Shader dafür geladen werden soll.
func _build_sparks() -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.name = "Sparks"
	particles.emitting = false
	particles.one_shot = true
	# Fast alle Funken auf einmal – ein Meilenstein ist ein Schlag, kein Nebel.
	particles.explosiveness = 0.85
	particles.direction = Vector2.UP
	particles.spread = 22.0
	particles.gravity = Vector2.ZERO
	particles.scale_amount_min = SPARK_SIZE
	particles.scale_amount_max = SPARK_SIZE * 1.6
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	# Funken verlieren zum Ende hin ihre Deckkraft, statt hart zu verschwinden.
	particles.color_ramp = _spark_ramp()
	return particles


## Deckkraft-Verlauf eines Funkens über seine Lebensdauer.
func _spark_ramp() -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	ramp.colors = PackedColorArray([
		Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0),
	])
	return ramp


## Setzt den Schwarm auf die aktuelle Bildschirmgröße und lässt ihn los. Die
## Maße werden bei jedem Aufruf neu gelesen: das Fenster darf sich zwischen zwei
## Meilensteinen drehen (Handy, HT-E42).
func _emit_sparks(color: Color, amount: int) -> void:
	var screen: Vector2 = _root.size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return

	_sparks.position = Vector2(screen.x * 0.5, screen.y)
	_sparks.emission_rect_extents = Vector2(screen.x * 0.5, 2.0)
	_sparks.amount = maxi(1, amount)
	_sparks.color = color

	var travel: float = screen.y * SPARK_TRAVEL_RATIO
	_sparks.lifetime = 1.1
	_sparks.initial_velocity_min = travel / _sparks.lifetime * 0.7
	_sparks.initial_velocity_max = travel / _sparks.lifetime * 1.3

	# Ein noch laufender Schwarm wird abgebrochen, damit zwei Meilensteine kurz
	# hintereinander nicht zu doppelter Dichte führen.
	_sparks.restart()


# --- Ende und Abbruch -------------------------------------------------------

## Jede Berührung räumt einen laufenden Effekt sofort weg. Die Eingabe wird
## **nicht** verbraucht: wer während der Feier weiterbaut, soll weiterbauen.
func _input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		if event.is_pressed():
			_stop_tween()
			_finish()
			# Nur beim Abbruch hören auch die Funken auf: wer weitertippt, will
			# den Effekt weghaben, nicht seinen Rest sehen. Die schon fliegenden
			# laufen dabei aus, statt zu verschwinden.
			_sparks.emitting = false


## Das natürliche Ende: der Lichtsaum ist abgeklungen. Die Funken bleiben
## bewusst unangetastet – sie leben etwas länger als der Saum und würden sonst
## mitten im Flug abgeschnitten. `one_shot` beendet sie von selbst.
func _finish() -> void:
	_tween = null
	_glow.visible = false
	_glow.modulate.a = 0.0


func _stop_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


## Spieler-Einstellung „reduzierte Bewegung" (HT-153). Ohne Autoload (Tests)
## gilt sie als aus.
func _reduce_motion() -> bool:
	var settings := get_node_or_null(^"/root/Settings") as SettingsStore
	return settings != null and settings.get_bool(SettingsStore.KEY_REDUCE_MOTION)
