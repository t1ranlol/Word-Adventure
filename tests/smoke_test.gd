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

    var generator = load("res://scripts/level_generator.gd").new()
    # Explicit onboarding checks: levels 1-5 use three-letter answers only;
    # levels 6-10 introduce one extra answer, without longer words.
    for early_level in range(1, 11):
        var early: Dictionary = generator.generate(early_level, instance.dictionary_words)
        var expected_count := 3 if early_level <= 5 else 4
        if early.is_empty() or early["words"].size() != expected_count:
            push_error("Smoke test: beginner level structure is wrong at level " + str(early_level))
            quit(1)
            return
        if early["letters"].size() > 4:
            push_error("Smoke test: beginner wheel is too large at level " + str(early_level))
            quit(1)
            return
        for early_word in early["words"]:
            if early_word.length() != 3 or not _can_make_from(early_word, early["letters"]):
                push_error("Smoke test: beginner level contains a difficult or unsolvable word at level " + str(early_level))
                quit(1)
                return

    var checkpoints := [1, 5, 6, 10, 11, 20, 25, 50, 100, 199, 200, 201, 400, 800, 1200, 1600, 1800, 2000]
    for checkpoint in checkpoints:
        var generated: Dictionary = generator.generate(checkpoint, instance.dictionary_words)
        if generated.is_empty():
            push_error("Smoke test: generator failed at level " + str(checkpoint))
            quit(1)
            return
        if generated["words"].size() < 3 or generated["words"].size() > 7:
            push_error("Smoke test: invalid word count at level " + str(checkpoint))
            quit(1)
            return
        var generated_cells: Dictionary = {}
        var intersection_count := 0
        for generated_word in generated["words"]:
            if not _can_make_from(generated_word, generated["letters"]):
                push_error("Smoke test: wheel cannot form " + generated_word + " at level " + str(checkpoint))
                quit(1)
                return
            var generated_path: Array = generated["paths"][generated_word]
            for letter_index in range(generated_word.length()):
                var cell: Vector2i = generated_path[0] + generated_path[1] * letter_index
                var character: String = str(generated_word).substr(letter_index, 1)
                if generated_cells.has(cell):
                    if str(generated_cells[cell]) != character:
                        push_error("Smoke test: conflicting crossing at level " + str(checkpoint))
                        quit(1)
                        return
                    intersection_count += 1
                else:
                    generated_cells[cell] = character
        if intersection_count < 2:
            push_error("Smoke test: generated crossword has too few intersections at level " + str(checkpoint))
            quit(1)
            return
        if not _check_visible_runs(generated["words"], generated["paths"], generated["letters"]):
            push_error("Smoke test: visible crossword line is not a valid wheel word at level " + str(checkpoint))
            quit(1)
            return

    print("Smoke test passed: scene, dictionary, generated crosswords at 12 progression checkpoints.")
    quit(0)


func _check_current_level(instance: Node) -> bool:
    var total_letters := 0
    var longest_word := 0
    for word in instance.required_words:
        total_letters += word.length()
        longest_word = maxi(longest_word, word.length())
        if not instance.can_make_word(word):
            push_error("Smoke test: wheel letters cannot form required word " + word)
            return false
        if not instance.valid_words.has(word):
            push_error("Smoke test: required word is missing from valid words: " + word)
            return false

    if instance.letters.size() < longest_word:
        push_error("Smoke test: wheel has fewer letters than the longest answer.")
        return false

    if instance.board_cells.size() >= total_letters:
        push_error("Smoke test: crossword words do not appear to intersect.")
        return false

    return true


func _check_visible_runs(words: Array, paths: Dictionary, wheel: Array) -> bool:
    var board: Dictionary = {}
    for word in words:
        var path: Array = paths[word]
        for i in range(word.length()):
            var pos: Vector2i = path[0] + path[1] * i
            var letter: String = word.substr(i, 1)
            if board.has(pos) and str(board[pos]) != letter:
                return false
            board[pos] = letter
    for pos in board.keys():
        for step in [Vector2i(1, 0), Vector2i(0, 1)]:
            if board.has(pos - step):
                continue
            var run := ""
            var cursor: Vector2i = pos
            while board.has(cursor):
                run += str(board[cursor])
                cursor += step
            if run.length() >= 3 and (not words.has(run) or not _can_make_from(run, wheel)):
                return false
    return true


func _can_make_from(word: String, wheel: Array) -> bool:
    var counts: Dictionary = {}
    for letter in wheel:
        counts[letter] = int(counts.get(letter, 0)) + 1
    for i in range(word.length()):
        var letter := word.substr(i, 1)
        if int(counts.get(letter, 0)) <= 0:
            return false
        counts[letter] = int(counts[letter]) - 1
    return true
