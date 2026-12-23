extends Node
## Every mode in the shipping app uses The Crossing's terrain, vehicles and lighting.
## Load the signed art pack before the match scene. Keep the match's own scripts first.

func _ready() -> void:
    _deploy.call_deferred()

func _deploy() -> void:
    var resources := OS.get_executable_path().get_base_dir().get_base_dir().path_join("Resources")
    if OS.has_feature("editor"):
        resources = ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir()
    if not ProjectSettings.load_resource_pack(resources.path_join("Crossing.pck"),false):
        push_error("Could not open the bundled Crossing assets.")
        get_tree().quit(1)
        return
    for asset in ["valley.gd","chart.gd","match_sights.gd","models/field-kit.glb","models/crossing.glb",
                  "models/scout.glb","models/vanguard.glb","models/juggernaut.glb",
                  "models/battery.glb","models/mine.glb","models/supply.glb"]:
        if not ResourceLoader.exists("res://" + asset):
            push_error("Missing battlefield asset " + asset)
            get_tree().quit(1)
            return
    if get_tree().change_scene_to_file("res://battlefield.tscn") != OK:
        push_error("Could not open the match scene.")
        get_tree().quit(1)
