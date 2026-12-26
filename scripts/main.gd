extends Control

const SAVE_VERSION := 3
const REQUIRED_WORDS: Array[String] = ["СЛОВО", "СОВА", "ВОЛОС"]
const PUZZLE_LETTERS: Array[String] = ["С", "Л", "О", "В", "О", "А"]
const CELL_SIZE_BASE := 44.0
const HINT_LETTER_COST := 25
const HINT_WORD_COST := 60

var coins: int = 200
var level: int = 1

var letters: Array[String] = []
var dictionary_words: Array[String] = []
var valid_words: Array[String] = []
var found_words: Array[String] = []
var extra_words: Array[String] = []

var board_cells: Dictionary = {}
var revealed_cells: Dictionary = {}

var selected_indices: Array[int] = []
var current_word: String = ""
var dragging: bool = false
var pointer_position: Vector2 = Vector2.ZERO

var wheel_center: Vector2 = Vector2.ZERO
var wheel_radius: float = 90.0
var letter_positions: Array[Vector2] = []

var board_origin: Vector2 = Vector2.ZERO
var board_cell_size: float = CELL_SIZE_BASE
var message: String = "Проведи пальцем по буквам"
var level_completed: bool = false


func _ready() -> void:
    anchors_preset = Control.PRESET_FULL_RECT
    letters = PUZZLE_LETTERS.duplicate()
    build_crossword()
    load_word_database()
    load_progress()
    update_valid_words()
    queue_redraw()


func build_crossword() -> void:
    board_cells.clear()

    # Первое настоящее поле: три слова пересекаются в общей сетке.
    add_word_to_board("СЛОВО", Vector2i(1, 1), Vector2i(0, 1))
    add_word_to_board("СОВА", Vector2i(1, 1), Vector2i(1, 0))
    add_word_to_board("ВОЛОС", Vector2i(3, 1), Vector2i(0, 1))


func add_word_to_board(word: String, start: Vector2i, step: Vector2i) -> void:
    for i in range(word.length()):
        var cell_pos: Vector2i = start + step * i
        var letter: String = word.substr(i, 1)
        board_cells[cell_pos] = letter


func load_word_database() -> void:
    var path := "res://data/words.json"

    if not FileAccess.file_exists(path):
        message = "Словарь не найден — доступны слова уровня"
        return

    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        message = "Не удалось открыть словарь"
        return

    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        message = "Ошибка формата словаря"
        return

    var raw_words = parsed.get("words", [])
    if not raw_words is Array:
        message = "В словаре нет списка слов"
        return

    dictionary_words.clear()
    for item in raw_words:
        if item is String:
            var word: String = item.strip_edges().to_upper()
            if word.length() >= 3 and word.length() <= 8 and not dictionary_words.has(word):
                dictionary_words.append(word)

    # Слова текущего кроссворда должны быть доступны даже при неполном словаре.
    for required_word in REQUIRED_WORDS:
        if not dictionary_words.has(required_word):
            dictionary_words.append(required_word)

    message = "Составь три пересекающихся слова"


func update_valid_words() -> void:
    valid_words.clear()
    for word in dictionary_words:
        if can_make_word(word):
            valid_words.append(word)


func can_make_word(word: String) -> bool:
    var available: Dictionary = {}
    for letter in letters:
        available[letter] = int(available.get(letter, 0)) + 1

    for i in range(word.length()):
        var letter: String = word.substr(i, 1)
        if int(available.get(letter, 0)) <= 0:
            return false
        available[letter] = int(available[letter]) - 1

    return true


func _draw() -> void:
    var w: float = size.x
    var h: float = size.y
    var font = ThemeDB.fallback_font

    draw_rect(Rect2(Vector2.ZERO, size), Color("#172c25"))
    draw_rect(Rect2(0, 0, w, h), Color("#263e32"), false, 5.0)

    draw_string(font, Vector2(0, 58), "МИР СЛОВ",
        HORIZONTAL_ALIGNMENT_CENTER, w, 32, Color("#f4e8bd"))
    draw_string(font, Vector2(0, 96),
        "Уровень %d     Монеты: %d" % [level, coins],
        HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color("#ffffff"))

    draw_string(font, Vector2(0, 143), "СОСТАВЬ СЛОВО",
        HORIZONTAL_ALIGNMENT_CENTER, w, 23, Color("#e8d8ae"))
    draw_string(font, Vector2(0, 178), current_word,
        HORIZONTAL_ALIGNMENT_CENTER, w, 29, Color("#ffe4a3"))

    draw_hint_button(font, 0)
    draw_hint_button(font, 1)

    board_cell_size = min(CELL_SIZE_BASE, (w - 48.0) / 5.0)
    board_origin = Vector2((w - board_cell_size * 5.0) / 2.0, 226.0)

    draw_string(font, Vector2(0, 216), "КРОССВОРД",
        HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color("#f4e8bd"))

    for cell_pos in board_cells.keys():
        var rect := Rect2(
            board_origin + Vector2(cell_pos.x, cell_pos.y) * board_cell_size,
            Vector2(board_cell_size - 3.0, board_cell_size - 3.0)
        )
        draw_stone_cell(rect, font, str(board_cells[cell_pos]),
            bool(revealed_cells.get(cell_pos, false)))

    wheel_center = Vector2(w / 2.0, h - 160.0)
    wheel_radius = min(w * 0.25, 92.0)
    letter_positions.clear()

    for i in range(letters.size()):
        var angle: float = -PI / 2.0 + TAU * float(i) / float(letters.size())
        var pos: Vector2 = wheel_center + Vector2(cos(angle), sin(angle)) * wheel_radius
        letter_positions.append(pos)

    draw_string(font, Vector2(0, wheel_center.y - wheel_radius - 37.0),
        "БУКВЫ", HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color("#f4e8bd"))

    if selected_indices.size() > 0:
        for i in range(selected_indices.size() - 1):
            draw_line(letter_positions[selected_indices[i]],
                letter_positions[selected_indices[i + 1]],
                Color("#f5d58c"), 7.0, true)
        if dragging:
            draw_line(letter_positions[selected_indices[-1]], pointer_position,
                Color("#f5d58c"), 7.0, true)

    for i in range(letters.size()):
        var pos: Vector2 = letter_positions[i]
        var chosen: bool = selected_indices.has(i)
        var fill: Color = Color("#d6b879") if chosen else Color("#426653")
        draw_circle(pos + Vector2(0, 3), 34.0, Color("#0c1b15"))
        draw_circle(pos, 33.0, fill)
        draw_arc(pos, 33.0, 0, TAU, 48, Color("#f4e8bd"), 3.0)
        draw_string(font, pos + Vector2(-14, 10), letters[i],
            HORIZONTAL_ALIGNMENT_CENTER, 28, 27, Color("#ffffff"))

    var required_found := 0
    for word in REQUIRED_WORDS:
        if found_words.has(word):
            required_found += 1

    draw_string(font, Vector2(0, h - 53.0),
        "Слова кроссворда: %d / %d" % [required_found, REQUIRED_WORDS.size()],
        HORIZONTAL_ALIGNMENT_CENTER, w, 17, Color("#e8d8ae"))
    draw_string(font, Vector2(0, h - 25.0), message,
        HORIZONTAL_ALIGNMENT_CENTER, w, 16, Color("#ffffff"))


func draw_stone_cell(rect: Rect2, font, letter: String, revealed: bool) -> void:
    draw_rect(Rect2(rect.position + Vector2(2, 3), rect.size), Color("#111c17"))
    draw_rect(rect, Color("#927b59"))
    draw_rect(Rect2(rect.position + Vector2(3, 3), rect.size - Vector2(6, 6)),
        Color("#b39a70"))
    draw_rect(rect, Color("#e0c99a"), false, 2.0)

    if revealed:
        draw_string(font, rect.position + Vector2(0, rect.size.y * 0.70),
            letter, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 25, Color("#24362b"))


func hint_button_rect(index: int) -> Rect2:
    var w: float = size.x
    var button_width: float = (w - 36.0) / 2.0
    var x: float = 12.0 + float(index) * (button_width + 12.0)
    return Rect2(x, 185.0, button_width, 32.0)


func draw_hint_button(font, index: int) -> void:
    var rect := hint_button_rect(index)
    draw_rect(rect, Color("#354f40"))
    draw_rect(rect, Color("#bda779"), false, 2.0)
    var label := "Буква · %d" % HINT_LETTER_COST if index == 0 else "Слово · %d" % HINT_WORD_COST
    draw_string(font, rect.position + Vector2(0, 22), label,
        HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 16, Color("#fff1cc"))


func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            start_selection(event.position)
        else:
            finish_selection()
    elif event is InputEventScreenDrag:
        update_selection(event.position)
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            start_selection(event.position)
        else:
            finish_selection()
    elif event is InputEventMouseMotion and dragging:
        update_selection(event.position)


func start_selection(pos: Vector2) -> void:
    if level_completed:
        return

    if hint_button_rect(0).has_point(pos):
        use_letter_hint()
        return
    if hint_button_rect(1).has_point(pos):
        use_word_hint()
        return

    selected_indices.clear()
    current_word = ""
    pointer_position = pos
    dragging = false

    for i in range(letter_positions.size()):
        if pos.distance_to(letter_positions[i]) < 43.0:
            selected_indices.append(i)
            current_word = letters[i]
            dragging = true
            break

    queue_redraw()


func update_selection(pos: Vector2) -> void:
    if not dragging:
        return

    pointer_position = pos
    for i in range(letter_positions.size()):
        if pos.distance_to(letter_positions[i]) < 43.0:
            if not selected_indices.has(i):
                selected_indices.append(i)
                current_word += letters[i]
            break

    queue_redraw()


func finish_selection() -> void:
    if not dragging:
        return

    dragging = false
    submit_word(current_word)
    current_word = ""
    selected_indices.clear()
    save_progress()
    queue_redraw()


func submit_word(word: String) -> void:
    if word.is_empty():
        return

    if not valid_words.has(word):
        message = "Такого слова нет в словаре"
        return

    if found_words.has(word) or extra_words.has(word):
        message = "Это слово уже найдено"
        return

    if REQUIRED_WORDS.has(word):
        found_words.append(word)
        reveal_word(word)
        coins += 10
        message = "Верно! +10 монет"
        check_level_complete()
    else:
        extra_words.append(word)
        coins += 5
        message = "Дополнительное слово! +5 монет"


func reveal_word(word: String) -> void:
    for cell_pos in board_cells.keys():
        # Находим все клетки этого слова через координаты его маршрута.
        pass

    if word == "СЛОВО":
        reveal_path(Vector2i(1, 1), Vector2i(0, 1), word.length())
    elif word == "СОВА":
        reveal_path(Vector2i(1, 1), Vector2i(1, 0), word.length())
    elif word == "ВОЛОС":
        reveal_path(Vector2i(3, 1), Vector2i(0, 1), word.length())


func reveal_path(start: Vector2i, step: Vector2i, count: int) -> void:
    for i in range(count):
        revealed_cells[start + step * i] = true


func check_level_complete() -> void:
    for word in REQUIRED_WORDS:
        if not found_words.has(word):
            return

    level_completed = true
    message = "Уровень пройден! Все слова найдены"
    coins += 25
    save_progress()


func use_letter_hint() -> void:
    if coins < HINT_LETTER_COST:
        message = "Не хватает монет на подсказку"
        queue_redraw()
        return

    for word in REQUIRED_WORDS:
        if found_words.has(word):
            continue
        var start := Vector2i(1, 1)
        var step := Vector2i(0, 1)
        if word == "СОВА":
            step = Vector2i(1, 0)
        elif word == "ВОЛОС":
            start = Vector2i(3, 1)

        for i in range(word.length()):
            var cell_pos: Vector2i = start + step * i
            if not bool(revealed_cells.get(cell_pos, false)):
                coins -= HINT_LETTER_COST
                revealed_cells[cell_pos] = true
                message = "Открыта одна буква"
                save_progress()
                queue_redraw()
                return

    message = "Все буквы уже открыты"
    queue_redraw()


func use_word_hint() -> void:
    if coins < HINT_WORD_COST:
        message = "Не хватает монет на подсказку"
        queue_redraw()
        return

    for word in REQUIRED_WORDS:
        if found_words.has(word):
            continue

        coins -= HINT_WORD_COST
        found_words.append(word)
        reveal_word(word)
        message = "Открыто слово: " + word
        check_level_complete()
        save_progress()
        queue_redraw()
        return

    message = "Все слова уже найдены"
    queue_redraw()


func save_progress() -> void:
    var data := {
        "save_version": SAVE_VERSION,
        "coins": coins,
        "level": level,
        "found_words": found_words,
        "extra_words": extra_words,
        "revealed_cells": []
    }

    for cell_pos in revealed_cells.keys():
        data["revealed_cells"].append([cell_pos.x, cell_pos.y])

    var file := FileAccess.open("user://progress.json", FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(data))


func load_progress() -> void:
    if not FileAccess.file_exists("user://progress.json"):
        return

    var file := FileAccess.open("user://progress.json", FileAccess.READ)
    if file == null:
        return

    var data = JSON.parse_string(file.get_as_text())
    if not data is Dictionary:
        return

    coins = int(data.get("coins", 200))
    level = int(data.get("level", 1))

    if int(data.get("save_version", 0)) < SAVE_VERSION:
        found_words.clear()
        extra_words.clear()
        revealed_cells.clear()
        save_progress()
        return

    found_words.assign(data.get("found_words", []))
    extra_words.assign(data.get("extra_words", []))

    var saved_cells = data.get("revealed_cells", [])
    if saved_cells is Array:
        for pair in saved_cells:
            if pair is Array and pair.size() == 2:
                revealed_cells[Vector2i(int(pair[0]), int(pair[1]))] = true

    for word in found_words:
        if REQUIRED_WORDS.has(word):
            reveal_word(word)

    level_completed = true
    for word in REQUIRED_WORDS:
        if not found_words.has(word):
            level_completed = false
            break
