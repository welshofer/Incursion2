extends Node
## Select a bundled scene before loading either renderer's scripts and resources.
## The release template deliberately disables command-line project path overrides.

func _ready() -> void:
    _deploy.call_deferred()

func _deploy() -> void:
    var scene := "res://battlefield.tscn"
    if OS.get_cmdline_user_args().has("--crossing"):
        var contents := OS.get_executable_path().get_base_dir().get_base_dir()
        if not ProjectSettings.load_resource_pack(contents.path_join("Resources/Crossing.pck")):
            push_error("Could not open the bundled Crossing assets.")
            get_tree().quit(1)
            return
        scene = "res://crossing.tscn"
        Engine.max_fps = 90
        get_viewport().msaa_3d = Viewport.MSAA_2X
        RenderingServer.directional_shadow_atlas_set_size(4096, false)
        RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
        get_window().title = "Incursion 2   ·   The Crossing"
    if get_tree().change_scene_to_file(scene) != OK:
        push_error("Could not open " + scene)
        get_tree().quit(1)
