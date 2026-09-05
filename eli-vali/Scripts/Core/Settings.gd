extends Node
class_name SettingsStore
## Spieler-Einstellungen, getrennt vom Spielstand (HT-153).
##
## Als Autoload trägt dieser Knoten den Namen `Settings`; die Klasse heißt
## bewusst anders (`SettingsStore`), gleiches Muster wie GameState/GameManager.
##
## Warum eine zweite Ablage neben `SaveManager`? Weil beides verschiedenen Dingen
## gehört: der Spielstand beschreibt **den Staat** (Geld, Gebäude, Wissen) und
## wird von „Neues Spiel" gelöscht; die Einstellungen beschreiben **den Spieler**
## (Schnellbau, Lautstärke HT-177, Haptik/Vibration HT-180, reduzierte
## Bewegung) und überleben jeden Neustart. Läge der Schnellbau-Schalter im
## Spielstand, stünde er nach jedem „Neues Spiel" wieder auf Aus – das wäre eine
## Bevormundung, keine Einstellung.
##
## Ablage: lesbares JSON in `user://settings.json`, ein flaches Objekt
## `schlüssel -> wert`. Beim Laden wird es über `defaults()` gelegt: unbekannte
## Schlüssel aus einer neueren Version bleiben erhalten, fehlende bekommen ihren
## Standardwert. Neue Einstellungen kommen damit ohne Formatbruch dazu – es
## reicht, sie in `defaults()` einzutragen.
##
## Eine kaputte oder fehlende Datei ist kein Fehlerfall, sondern schlicht „noch
## nichts eingestellt": es gelten die Voreinstellungen.

## Ablageort der Einstellungen.
const SETTINGS_PATH: String = "user://settings.json"

## Während des Schreibens genutzte Zwischendatei – erst vollständig schreiben,
## dann atomar umbenennen (gleiches Muster wie beim Spielstand).
const SETTINGS_PATH_TMP: String = "user://settings.json.tmp"

# --- Schlüssel -------------------------------------------------------------
# Ein `const` je Einstellung statt loser Strings im Code: so findet ein Umbenennen
# alle Stellen und ein Tippfehler fällt beim Parsen auf.

## Schnellbau (HT-152): ein Tipp auf eine gültige Zelle baut sofort, ohne den
## zusätzlichen Bestätigen-Schritt.
const KEY_QUICK_BUILD: StringName = &"quick_build"

## Reduzierte Bewegung (HT-180): Übergänge und Effekte werden übersprungen statt
## animiert. Bereits hier angelegt, weil die Freischalt-Überblendung der
## Bau-Karten (HT-193) sie schon respektieren soll.
const KEY_REDUCE_MOTION: StringName = &"reduce_motion"

# --- Ton & Haptik (Epic HT-E44) ----------------------------------------------
# Vier Regler statt einem: wer die Musik leiser dreht, will meist trotzdem hören,
# ob sein Bau angekommen ist. Gespeichert wird **linear 0..1** – so, wie der
# Regler steht. Die Umrechnung nach Dezibel gehört dem `AudioDirector`; stünde
# sie hier, hätte die Einstellung zwei Wahrheiten (Zahl und Kurve).

## Summenlautstärke (HT-177). Wirkt auf alles, auch auf die Musik.
const KEY_VOLUME_MASTER: StringName = &"volume_master"

## Lautstärke der Musikschichten (HT-225).
const KEY_VOLUME_MUSIC: StringName = &"volume_music"

## Lautstärke der Weltklänge: bauen, abreißen, fertig werden (HT-224).
const KEY_VOLUME_SFX: StringName = &"volume_sfx"

## Lautstärke der Oberflächen-Klänge: Menüs, Karten, Skills (HT-224).
const KEY_VOLUME_UI: StringName = &"volume_ui"

## Lautstärke des Umgebungs-Klangbetts: Wind, Vögel, Stadt (HT-207).
##
## Ein **fünfter** Regler, obwohl vier schon viel sind. Der Grund steht im
## Ticket: das Klangbett läuft dauernd und ist das Erste, was jemand leiser
## dreht, der nebenbei Musik hört – und wenn er dafür auch seine Bau-Klänge
## verlöre, drehte er stattdessen alles ab.
const KEY_VOLUME_AMBIENCE: StringName = &"volume_ambience"

## Räumliche Gebäude-Geräusche in der Welt (HT-208). Voreinstellung **an**.
##
## Als eigener Schalter und nicht als „Umgebung auf null", weil es zwei
## verschiedene Dinge sind: das Klangbett ist Kulisse, die Gebäude-Geräusche sind
## Orientierung. Und es ist der Schalter, den jemand mit einem schwachen Gerät
## als Erstes umlegen soll – deshalb steht er dort, wo man ihn findet.
const KEY_WORLD_SOUNDS: StringName = &"world_sounds"

## Vibration (HT-180). Voreinstellung **an**: die kurze Rückmeldung im Daumen
## ist auf dem Handy ein Teil der Bedienung, kein Effekt. Auf Geräten ohne
## Vibration bleibt der Schalter folgenlos – `Haptics` fragt zuerst das Gerät.
const KEY_HAPTICS: StringName = &"haptics"

# --- Skill-Tree (HT-160 / HT-163) -------------------------------------------
# Wo der Spieler im Baum zuletzt war, gehört zu ihm und nicht zum Staat: nach
# einem "Neues Spiel" soll er seinen Reiter und seinen Filter wiederfinden.

## Zuletzt gewählter Kategorie-Reiter im Skill-Tree (Ast-Schlüssel, leer =
## Gesamtsicht "Alle").
const KEY_SKILL_TAB: StringName = &"skill_tab"

## Zuletzt gewählter Filter im Skill-Tree: 0 = alles, 1 = nur verfügbar,
## 2 = nur bezahlbar (siehe `SkillTreeUI.Filter`).
const KEY_SKILL_FILTER: StringName = &"skill_filter"

## Ist die Empfehlungs-Zeile im Skill-Tree ausgeblendet? Die Empfehlung ist
## Hilfe, kein Zwang - wer sie wegklickt, soll sie weggeklickt lassen können.
const KEY_SKILL_HINT_HIDDEN: StringName = &"skill_hint_hidden"

## Eine Einstellung hat sich geändert. Zuhörer (Platzier-Leiste, Pause-Menü)
## ziehen daraufhin nach – so bleibt die Einstellung eine Quelle der Wahrheit,
## auch wenn sie an zwei Stellen bedienbar ist.
signal changed(key: StringName, value: Variant)

# schlüssel (String) -> wert. Bewusst `String` als Schlüssel, weil JSON nichts
# anderes kennt; die `get_*`/`set_value`-API nimmt trotzdem `StringName` an.
var _values: Dictionary = {}


func _ready() -> void:
	# Weiterlaufen, während das Pause-Menü den Baum anhält – dort wird der
	# Schnellbau-Schalter bedient.
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()


## Die Voreinstellungen – zugleich die Liste aller bekannten Schlüssel. Neue
## Einstellungen werden hier eingetragen und sind damit sofort les- und
## speicherbar.
static func defaults() -> Dictionary:
	return {
		String(KEY_QUICK_BUILD): false,
		String(KEY_REDUCE_MOTION): false,
		# Die Rangfolge ist Absicht und in `AudioDirector.MIX_ORDER` begründet:
		# Welt-Klänge zuerst, dann die Oberfläche, dann die Musik, zuletzt die
		# Umgebung. Alles, was dauernd läuft, steht unter dem, was auf eine
		# Handlung antwortet – sonst überdeckt die Kulisse die Rückmeldung.
		String(KEY_VOLUME_MASTER): 0.8,
		String(KEY_VOLUME_MUSIC): 0.5,
		String(KEY_VOLUME_SFX): 0.9,
		String(KEY_VOLUME_UI): 0.55,
		String(KEY_VOLUME_AMBIENCE): 0.4,
		String(KEY_WORLD_SOUNDS): true,
		String(KEY_HAPTICS): true,
		String(KEY_SKILL_TAB): "",
		String(KEY_SKILL_FILTER): 0,
		String(KEY_SKILL_HINT_HIDDEN): false,
	}


## Wert einer Einstellung. Unbekannte Schlüssel liefern `fallback`.
func get_value(key: StringName, fallback: Variant = null) -> Variant:
	return _values.get(String(key), fallback)


## Wert einer Einstellung als `bool` (Voreinstellung aus `defaults()`, sonst
## `false`). Die bequeme Form für Schalter.
func get_bool(key: StringName) -> bool:
	return bool(get_value(key, defaults().get(String(key), false)))


## Setzt eine Einstellung, schreibt sie sofort weg und meldet die Änderung.
## Ein unveränderter Wert tut nichts (kein Signal, kein Schreibzugriff).
func set_value(key: StringName, value: Variant) -> void:
	var name := String(key)
	if _values.has(name) and _values[name] == value:
		return
	_values[name] = value
	save()
	changed.emit(key, value)


## Ist „reduzierte Bewegung" (HT-180) eingeschaltet?
##
## Statisch und hier, weil inzwischen ein halbes Dutzend UI-Stellen dieselbe
## Frage stellt und jede ihren eigenen Helfer dafür hatte – sechs Kopien
## derselben zwei Zeilen sind sechs Gelegenheiten, die Antwort auseinanderlaufen
## zu lassen. Ohne laufendes `Settings`-Autoload (Unit-Test) gilt „nein": eine
## Animation zu zeigen ist der harmlosere Fehler.
static func motion_reduced() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var store := tree.root.get_node_or_null(^"Settings") as SettingsStore
	return store != null and store.get_bool(KEY_REDUCE_MOTION)


## Alle Einstellungen als Kopie (Debug, Tests).
func get_all() -> Dictionary:
	return _values.duplicate()


## Setzt alles auf die Voreinstellungen zurück und schreibt sie weg.
func reset_to_defaults() -> void:
	var previous: Dictionary = _values
	_values = defaults()
	save()
	for name in _values:
		if not previous.has(name) or previous[name] != _values[name]:
			changed.emit(StringName(name), _values[name])


## Liest `SETTINGS_PATH`. Fehlt die Datei oder ist sie kaputt, gelten die
## Voreinstellungen – ohne Fehler und ohne dass die Datei angefasst wird.
func load_settings() -> void:
	_values = defaults()
	if not FileAccess.file_exists(SETTINGS_PATH):
		return

	var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if file == null:
		push_warning("SettingsStore: Einstellungen nicht lesbar (%s) – Voreinstellungen." % SETTINGS_PATH)
		return
	var text := file.get_as_text()
	file.close()

	_values = merge_with_defaults(decode(text))


## Schreibt die Einstellungen atomar nach `SETTINGS_PATH`. `true` bei Erfolg.
func save() -> bool:
	var file := FileAccess.open(SETTINGS_PATH_TMP, FileAccess.WRITE)
	if file == null:
		push_warning("SettingsStore: Einstellungen nicht schreibbar (%s)." % SETTINGS_PATH_TMP)
		return false
	file.store_string(encode(_values))
	file.close()

	var dir := DirAccess.open("user://")
	if dir == null:
		push_warning("SettingsStore: user://-Verzeichnis nicht erreichbar.")
		return false
	var err := dir.rename(SETTINGS_PATH_TMP.get_file(), SETTINGS_PATH.get_file())
	if err != OK:
		push_warning("SettingsStore: Einstellungen nicht ersetzbar (Fehler %d)." % err)
		return false
	return true


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Legt gelesene Werte über die Voreinstellungen: fehlende Schlüssel bekommen
## ihren Standard, unbekannte Schlüssel (aus einer neueren Version) bleiben
## erhalten. Genau das macht das Format erweiterbar, ohne zu brechen.
static func merge_with_defaults(stored: Dictionary) -> Dictionary:
	var merged: Dictionary = defaults()
	for name in stored:
		merged[name] = stored[name]
	return merged


## Einstellungen -> hübsch eingerückter JSON-Text.
static func encode(values: Dictionary) -> String:
	return JSON.stringify(values, "\t")


## JSON-Text -> Dictionary. Leeres Dictionary, wenn der Text kein JSON-Objekt
## ist (abgeschnittene oder von Hand verhunzte Datei).
static func decode(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}
