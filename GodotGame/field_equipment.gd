extends RefCounted
## Models live in the field pack. Only the Swift snapshot decides what exists,
## which gun has turned, who captured it and when a mine becomes live.

const COLORS = [Color("cfb981"),Color("79dfff"),Color("ff6854"),Color("ffcf42"),Color("67f1a0")]
const SUPPLIES = {
	"health":Color("86f7ab"), "ammo":Color("ffd666"), "shield":Color("68dcff"),
	"speed":Color("b5fb50"), "attackBoost":Color("ff9040"), "nuke":Color("ff534b")
}
var field
var scenes = {}
var lamps = {}
var ring_meshes: Dictionary[Vector2,TorusMesh] = {}

func _init(valley):
	field = valley
	for model in ["supply", "mine", "battery"]:
		scenes[model] = load("res://models/%s.glb" % model)

func light(color: Color) -> StandardMaterial3D:
	if not lamps.has(color):
		var mat = StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.24
		lamps[color] = mat
	return lamps[color]

func equipment(model: String) -> Node3D:
	var node = scenes[model].instantiate()
	field._dress(node,-1)
	return node

func ring(radius: float, color: Color, width := 0.014) -> MeshInstance3D:
	var node = MeshInstance3D.new()
	# Four fixed profiles in the field. Keep color and visibility on each node.
	var profile = Vector2(radius-width,radius+width)
	var mesh: TorusMesh = ring_meshes.get(profile)
	if mesh == null:
		mesh = TorusMesh.new()
		mesh.inner_radius = profile.x
		mesh.outer_radius = profile.y
		mesh.rings = 64
		mesh.ring_segments = 6
		ring_meshes[profile] = mesh
	node.mesh = mesh
	node.material_override = light(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position.y = .035
	return node

func cache(kind: String) -> Node3D:
	var box = equipment("supply")
	var color = SUPPLIES.get(kind,Color.WHITE)
	box.find_child("Clasps*",true,false).material_override = light(color)
	for mark in box.find_children("Mark_*","MeshInstance3D",true,false):
		mark.visible = mark.name == "Mark_" + kind
		if mark.visible: mark.material_override = light(color.lightened(.48))
	box.add_child(ring(.507,color,.011))
	return box

func mine() -> Dictionary:
	var body = equipment("mine")
	var rim = ring(.309,Color.WHITE,.012)
	body.add_child(rim)
	return {"node":body, "rim":rim, "primer":body.find_child("Primer*",true,false)}

func arm(device: Dictionary, ticks: int):
	var lamp = light(Color("f9d462") if ticks>0 else Color("ff5a38"))
	device.rim.material_override = lamp
	device.primer.material_override = lamp

func battery() -> Dictionary:
	var base = equipment("battery")
	var rim = ring(.754,COLORS[0],.021)
	base.add_child(rim)
	return {"node":base, "rim":rim, "intact":base.find_child("Emplacement*",true,false),
			"turret":base.find_child("Traverse*",true,false), "damaged":base.find_child("Wreck*",true,false)}

func aim(gun: Dictionary, state: Dictionary):
	var owner = int(state.ownerPlayerIndex)
	gun.turret.rotation.y = state.turretAngle
	gun.intact.visible = state.health > 0
	gun.damaged.visible = not gun.intact.visible
	gun.rim.material_override = light(COLORS[owner])
