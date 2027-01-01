extends RefCounted

const DEFAULTS={"drive_forward":KEY_W,"drive_back":KEY_S,"turn_left":KEY_A,"turn_right":KEY_D,"turret_left":KEY_LEFT,"turret_right":KEY_RIGHT,"fire":KEY_SPACE,"ability":KEY_E,"mine":KEY_M,"tactical_map":KEY_TAB,"inspect":KEY_C}
const TITLES={"drive_forward":"Drive forward","drive_back":"Reverse","turn_left":"Turn left","turn_right":"Turn right","turret_left":"Turret left","turret_right":"Turret right","fire":"Fire cannon","ability":"Ability","mine":"Drop mine","tactical_map":"Tactical map","inspect":"Inspect / return to tank"}
var keys=DEFAULTS.duplicate()

func load_settings(settings: ConfigFile):
	var proposed={};var occupied={}
	for action in DEFAULTS:
		var key=settings.get_value("bindings",action,DEFAULTS[action])
		if not key is int or key<=0 or key in [KEY_ESCAPE,KEY_F3] or occupied.has(key):
			keys=DEFAULTS.duplicate();apply();return
		proposed[action]=key;occupied[key]=true
	keys=proposed;apply()

func apply():
	for action in keys:
		var name="inc_"+action
		if not InputMap.has_action(name):InputMap.add_action(name)
		InputMap.action_erase_events(name)
		var event=InputEventKey.new();event.physical_keycode=keys[action];InputMap.action_add_event(name,event)

func rebind(action: String, key: int) -> String:
	if not keys.has(action) or key<=0:return "Choose a keyboard key."
	if key in [KEY_ESCAPE,KEY_F3]:return "Escape and F3 are reserved for the menu and diagnostics."
	for other in keys:
		if other!=action and keys[other]==key:return "Already assigned to "+TITLES[other]+"."
	keys[action]=key;apply();return ""

func reset():keys=DEFAULTS.duplicate();apply()
func save(settings: ConfigFile):
	for action in keys:settings.set_value("bindings",action,keys[action])
func title(action: String) -> String:
	return key_title(keys[action])
func key_title(code: int) -> String:
	var logical=code if DisplayServer.get_name()=="headless" else DisplayServer.keyboard_get_keycode_from_physical(code)
	return OS.get_keycode_string(logical if logical!=0 else code)
func is_bound(code: int) -> bool:return keys.find_key(code)!=null
func shortcut(code: int, command: String) -> String:
	return "" if is_bound(code) else "%s   %s"%[key_title(code),command]
func down(action: String) -> bool:return Input.is_action_pressed("inc_"+action)
func event_is(event: InputEvent, action: String) -> bool:return event.is_action_pressed("inc_"+action)

# Export only effective, validated bindings. The digest ties hints to the saved config.
func publish_presentation(settings_path: String, mouse_aim: bool) -> Error:
	var titles={}
	for action in keys:titles[action]=title(action)
	var payload={"version":1,"titles":titles,"mouseAim":mouse_aim,"settingsSHA256":FileAccess.get_sha256(settings_path) if FileAccess.file_exists(settings_path) else ""}
	var destination=settings_path+".controls.json"
	var temporary=destination+".tmp"
	var file=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_string(JSON.stringify(payload));file.flush()
	var result=file.get_error();file.close()
	if result==OK:result=DirAccess.rename_absolute(temporary,destination)
	if result!=OK:DirAccess.remove_absolute(temporary)
	return result
