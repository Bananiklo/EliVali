extends RefCounted
class_name SettingsSwitches
## Die Einstellungs-Schalter als Baustein (HT-153, HT-172).
##
## Es sind zwei Schalter, und sie stehen an zwei Stellen: im Pause-Menü während
## des Spiels und im Startbildschirm davor. Beide bauen sie aus derselben Quelle
## und schreiben in dieselbe (`Settings`), damit ein Schalter nicht an einer
## Stelle etwas anderes bedeutet als an der anderen.
##
## Reine Aufbau-Hilfe ohne eigenen Zustand: der Wahrheitswert lebt im
## `Settings`-Autoload, dieses Skript legt nur die Bedienelemente darüber.

## Ein Schalter je Eintrag: Schlüssel, Beschriftung und der Satz darunter, der
## sagt, was er bewirkt. Reihenfolge = Anzeigereihenfolge.
const ENTRIES: Array[Dictionary] = [
	{
		"key": SettingsStore.KEY_QUICK_BUILD,
		"caption": "Direkt bauen",
		"hint": "Ein Tipp auf ein freies Feld baut sofort – ohne Bestätigen.",
	},
	{
		"key": SettingsStore.KEY_REDUCE_MOTION,
		"caption": "Reduzierte Bewegung",
		"hint": "Übergänge und Effekte werden übersprungen statt animiert.",
	},
	{
		"key": SettingsStore.KEY_DAY_CYCLE,
		"caption": "Tag- und Nachtwechsel",
		"hint": "Das Licht über dem Staat wandert langsam durch den Tag.",
	},
]


## Baut die Schalter untereinander in eine eigene Spalte. Ohne `Settings`
## (Szene ohne Autoloads) bleibt die Spalte leer, statt zu scheitern.
static func build(settings: SettingsStore) -> VBoxContainer:
	var column := UiBuild.vbox(UiTokens.SPACE_SM)
	column.name = "SettingsSwitches"
	if settings == null:
		return column

	for entry in ENTRIES:
		column.add_child(_switch(settings, entry))
	return column


static func _switch(settings: SettingsStore, entry: Dictionary) -> CheckButton:
	var key: StringName = entry["key"]
	var toggle := CheckButton.new()
	toggle.name = "Switch_%s" % key
	toggle.text = entry["caption"]
	toggle.tooltip_text = entry["hint"]
	toggle.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.set_pressed_no_signal(settings.get_bool(key))
	toggle.toggled.connect(func(enabled: bool) -> void: settings.set_value(key, enabled))
	return toggle
