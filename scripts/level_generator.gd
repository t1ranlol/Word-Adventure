class_name LevelGenerator
extends RefCounted

const MAX_BOARD_SIDE := 8
const MAX_WHEEL_LETTERS := 8
const MIN_WORD_LENGTH := 3

var rng := RandomNumberGenerator.new()


func generate(level_number: int, dictionary: Array[String]) -> Dictionary:
    if dictionary.size() < 3:
        return {}
    rng.seed = int(level_number) * 7919 + 104729
    var progress := clampf(float(level_number - 1) / 1999.0, 0.0, 1.0)
    var target_words := 3 + int(floor(progress * 4.0))
    var min_anchor := 4 if progress < 0.18 else 5
    var max_anchor := 6 if progress < 0.35 else 8
    var anchors: Array[String] = []
    for word in dictionary:
        if word.length() >= min_anchor and word.length() <= max_anchor:
            anchors.append(word)
    if anchors.is_empty():
        return {}
    _shuffle(anchors)
    var attempts := mini(anchors.size(), 90)
    for attempt in range(attempts):
        var anchor: String = anchors[attempt]
        var wheel := _make_wheel(anchor, dictionary, progress)
        if wheel.size() < 4 or wheel.size() > MAX_WHEEL_LETTERS:
            continue
        var candidates: Array[String] = []
        for word in dictionary:
            if word != anchor and word.length() >= MIN_WORD_LENGTH and _can_make(word, wheel):
                candidates.append(word)
        _shuffle(candidates)
        candidates.sort_custom(func(a: String, b: String) -> bool:
            return a.length() > b.length()
        )
        var placed := _build_layout(anchor, candidates, target_words)
        if placed.size() >= 3:
            var words: Array[String] = []
            for placed_word in placed.keys():
                words.append(str(placed_word))
            words.sort()
            var paths: Dictionary = {}
            for word in words:
                paths[word] = placed[word]
            if _validate_layout(words, paths) and _all_words_makeable(words, wheel) and _validate_board_runs(words, paths, wheel):
                return {
                    "words": words,
                    "letters": wheel,
                    "paths": paths,
                    "difficulty": _difficulty_data(level_number, progress, words, wheel)
                }
    return {}


func _make_wheel(anchor: String, dictionary: Array[String], progress: float) -> Array[String]:
    var wheel: Array[String] = []
    for i in range(anchor.length()):
        wheel.append(anchor.substr(i, 1))
    var extra_count := 1 + int(floor(progress * 2.0))
    var alphabet := "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"
    for i in range(extra_count):
        if wheel.size() >= MAX_WHEEL_LETTERS:
            break
        var letter := alphabet.substr(rng.randi_range(0, alphabet.length() - 1), 1)
        if rng.randf() < 0.45 and wheel.size() < MAX_WHEEL_LETTERS:
            wheel.append(letter)
        else:
            var source_word: String = dictionary[rng.randi_range(0, dictionary.size() - 1)]
            var source_letter := source_word.substr(rng.randi_range(0, source_word.length() - 1), 1)
            wheel.append(source_letter)
    _shuffle(wheel)
    return wheel


func _build_layout(anchor: String, candidates: Array[String], target_words: int) -> Dictionary:
    var board: Dictionary = {}
    var paths: Dictionary = {}
    var start := Vector2i(0, 0)
    var step := Vector2i(1, 0)
    _write_word(board, anchor, start, step)
    paths[anchor] = [start, step]
    var used: Dictionary = {anchor: true}
    for candidate in candidates:
        if paths.size() >= target_words:
            break
        var placement := _find_crossing(candidate, board, paths)
        if placement.is_empty():
            continue
        _write_word(board, candidate, placement["start"], placement["step"])
        paths[candidate] = [placement["start"], placement["step"]]
        used[candidate] = true
    if paths.size() < 3:
        return {}
    return paths


func _find_crossing(word: String, board: Dictionary, paths: Dictionary) -> Dictionary:
    var options: Array[Dictionary] = []
    for cell in board.keys():
        var existing_letter: String = str(board[cell])
        for i in range(word.length()):
            if word.substr(i, 1) != existing_letter:
                continue
            for step in [Vector2i(0, 1), Vector2i(1, 0)]:
                var start: Vector2i = cell - step * i
                if _can_place(word, start, step, board):
                    options.append({"start": start, "step": step})
    if options.is_empty():
        return {}
    return options[rng.randi_range(0, options.size() - 1)]


func _can_place(word: String, start: Vector2i, step: Vector2i, board: Dictionary) -> bool:
    var intersections := 0
    var min_x := start.x
    var min_y := start.y
    var max_x := start.x + step.x * (word.length() - 1)
    var max_y := start.y + step.y * (word.length() - 1)
    for cell in board.keys():
        min_x = mini(min_x, cell.x)
        min_y = mini(min_y, cell.y)
        max_x = maxi(max_x, cell.x)
        max_y = maxi(max_y, cell.y)
    min_x = mini(min_x, start.x)
    min_y = mini(min_y, start.y)
    max_x = maxi(max_x, start.x + step.x * (word.length() - 1))
    max_y = maxi(max_y, start.y + step.y * (word.length() - 1))
    if max_x - min_x + 1 > MAX_BOARD_SIDE or max_y - min_y + 1 > MAX_BOARD_SIDE:
        return false
    for i in range(word.length()):
        var cell_pos: Vector2i = start + step * i
        var letter := word.substr(i, 1)
        if board.has(cell_pos):
            if str(board[cell_pos]) != letter:
                return false
            intersections += 1
        else:
            # Check only the word's outer ends. Checking every empty cell here
            # rejects the cells immediately beside a valid crossing.
            if i == 0 and board.has(cell_pos - step):
                return false
            if i == word.length() - 1 and board.has(cell_pos + step):
                return false
    return intersections > 0


func _write_word(board: Dictionary, word: String, start: Vector2i, step: Vector2i) -> void:
    for i in range(word.length()):
        board[start + step * i] = word.substr(i, 1)


func _validate_layout(words: Array[String], paths: Dictionary) -> bool:
    var cells: Dictionary = {}
    var shared := 0
    for word in words:
        if not paths.has(word):
            return false
        var path: Array = paths[word]
        for i in range(word.length()):
            var pos: Vector2i = path[0] + path[1] * i
            var letter := word.substr(i, 1)
            if cells.has(pos):
                if str(cells[pos]) != letter:
                    return false
                shared += 1
            else:
                cells[pos] = letter
    return shared >= words.size() - 1


func _validate_board_runs(words: Array[String], paths: Dictionary, wheel: Array[String]) -> bool:
    # Validate the actual visible horizontal and vertical runs, not only the
    # individual word paths. This prevents accidental longer-looking answers.
    var board: Dictionary = {}
    for word in words:
        if not paths.has(word):
            return false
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
            if run.length() >= MIN_WORD_LENGTH:
                if not words.has(run) or not _can_make(run, wheel):
                    return false
    return true


func _all_words_makeable(words: Array[String], wheel: Array[String]) -> bool:
    # Every crossword answer must be constructible from the exact wheel letters.
    for word in words:
        if not _can_make(word, wheel):
            return false
    return wheel.size() >= _longest_word_length(words)


func _longest_word_length(words: Array[String]) -> int:
    var longest := 0
    for word in words:
        longest = maxi(longest, word.length())
    return longest


func _can_make(word: String, wheel: Array[String]) -> bool:
    var counts: Dictionary = {}
    for letter in wheel:
        counts[letter] = int(counts.get(letter, 0)) + 1
    for i in range(word.length()):
        var letter := word.substr(i, 1)
        if int(counts.get(letter, 0)) <= 0:
            return false
        counts[letter] = int(counts[letter]) - 1
    return true


func _shuffle(items: Array) -> void:
    for i in range(items.size() - 1, 0, -1):
        var j := rng.randi_range(0, i)
        var temp = items[i]
        items[i] = items[j]
        items[j] = temp


func _difficulty_data(level_number: int, progress: float, words: Array[String], wheel: Array[String]) -> Dictionary:
    return {
        "world": int((level_number - 1) / 200) + 1,
        "level_in_world": int((level_number - 1) % 200) + 1,
        "target_words": 3 + int(floor(progress * 4.0)),
        "actual_words": words.size(),
        "wheel_letters": wheel.size(),
        "progress": progress
    }
