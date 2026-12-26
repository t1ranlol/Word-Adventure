extends SceneTree

func _initialize() -> void:
    call_deferred("_run_smoke_test")


func _run_smoke_test() -> void:
    var packed_scene: PackedScene = load("res://scenes/main.tscn")
    if packed_scene == null:
        push_error("Smoke test: main scene could not be loaded.")
        quit(1)
        return

    var instance: Node = packed_scene.instantiate()
    if instance == null or instance.get_script() == null:
        push_error("Smoke test: main scene script could not be loaded.")
        quit(1)
        return

    root.add_child(instance)
    await process_frame
    print("Smoke test passed: main scene and script loaded.")
    quit(0)
