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

    if instance.required_words.is_empty():
        push_error("Smoke test: first level has no required words.")
        quit(1)
        return

    if instance.dictionary_words.is_empty():
        push_error("Smoke test: Russian word dictionary was not loaded.")
        quit(1)
        return

    if not _check_current_level(instance):
        quit(1)
        return

    instance.level = 2
    instance.apply_level()
    if not _check_current_level(instance):
        quit(1)
        return

    print("Smoke test passed: scene, dictionary, word letters, and both crossword levels.")
    quit(0)


func _check_current_level(instance: Node) -> bool:
    var total_letters := 0
    for word in instance.required_words:
        total_letters += word.length()
        if not instance.can_make_word(word):
            push_error("Smoke test: wheel letters cannot form required word " + word)
            return false
        if not instance.valid_words.has(word):
            push_error("Smoke test: required word is missing from valid words: " + word)
            return false

    if instance.board_cells.size() >= total_letters:
        push_error("Smoke test: crossword words do not appear to intersect.")
        return false

    return true
