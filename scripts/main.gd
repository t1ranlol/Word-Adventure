
extends Control

var coins: int = 200
var level: int = 1

var letters: Array[String] = ["С", "Л", "О", "В", "О"]
var dictionary_words: Array[String] = []
var valid_words: Array[String] = []
var found_words: Array[String] = []

var selected_indices: Array[int] = []
var current_word: String = ""
var dragging: bool = false
var pointer_position: Vector2 = Vector2.ZERO

var wheel_center: Vector2
var wheel_radius: float = 125.0
var letter_positions: Array[Vector2] = []

var message: String = "Проведи пальцем по буквам"

func _ready() -> void:
    anchors_preset = Control.PRESET_FULL_RECT
    load_word_database()
    load_progress()
    update_valid_words()
    queue_redraw()


func load_word_database() -> void:
    var path = "res://data/words.json"

    if not FileAccess.file_exists(path):
        message = "Файл словаря не найден!"
        return

    var file = FileAccess.open(path, FileAccess.READ)

    if file == null:
        message = "Не удалось открыть словарь!"
        return

    var parsed = JSON.parse_string(file.get_as_text())

    if not parsed is Dictionary:
        message = "Ошибка формата словаря!"
        return

    var raw_words = parsed.get("words", [])

    if not raw_words is Array:
        message = "В словаре нет списка слов!"
        return

    dictionary_words.clear()

    for item in raw_words:
        if item is String:
            var word = item.strip_edges().to_upper()

            if word.length() >= 3 and word.length() <= 8:
                if not dictionary_words.has(word):
                    dictionary_words.append(word)

    message = "Словарь загружен: %d слов" % dictionary_words.size()


func update_valid_words() -> void:
    valid_words.clear()

    for word in dictionary_words:
        if can_make_word(word):
            valid_words.append(word)


func can_make_word(word: String) -> bool:
    var available = {}

    for letter in letters:
        available[letter] = int(available.get(letter, 0)) + 1

    for i in range(word.length()):
        var letter = word.substr(i, 1)

        if int(available.get(letter, 0)) <= 0:
            return false

        available[letter] = int(available[letter]) - 1

    return true


func _draw() -> void:
    var w = size.x
    var h = size.y

    draw_rect(Rect2(Vector2.ZERO, size), Color("#102820"))

    var font = ThemeDB.fallback_font

    draw_string(font, Vector2(0, 65), "МИР СЛОВ",
        HORIZONTAL_ALIGNMENT_CENTER, w, 30, Color("#f4e8bd"))

    draw_string(font, Vector2(0, 105),
        "Уровень %d     Монеты: %d" % [level, coins],
        HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color.WHITE)

    draw_string(font, Vector2(0, 155), "СОСТАВЬ СЛОВО",
        HORIZONTAL_ALIGNMENT_CENTER, w, 25, Color.WHITE)

    draw_string(font, Vector2(0, 205), current_word,
        HORIZONTAL_ALIGNMENT_CENTER, w, 32, Color("#f4e8bd"))

    var grid_y = 250.0
    var cell_size = 48.0
    var grid_x = (w - cell_size * 5) / 2.0

    draw_string(font, Vector2(0, grid_y - 20),
        "Кроссворд", HORIZONTAL_ALIGNMENT_CENTER, w, 19, Color.WHITE)

    for i in range(5):
        var rect = Rect2(
            Vector2(grid_x + i * cell_size, grid_y),
            Vector2(cell_size - 3, cell_size - 3)
        )
        draw_rect(rect, Color("#78664c"))
        draw_rect(rect, Color("#c6ae7c"), false, 2.0)

    draw_string(font, Vector2(0, grid_y + 100),
        "Буквы", HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color.WHITE)

    wheel_center = Vector2(w / 2.0, h - 235.0)
    wheel_radius = min(w * 0.34, 125.0)
    letter_positions.clear()

    for i in range(letters.size()):
        var angle = -PI / 2.0 + TAU * float(i) / letters.size()
        var pos = wheel_center + Vector2(cos(angle), sin(angle)) * wheel_radius
        letter_positions.append(pos)

    if selected_indices.size() > 0:
        for i in range(selected_indices.size() - 1):
            draw_line(
                letter_positions[selected_indices[i]],
                letter_positions[selected_indices[i + 1]],
                Color("#f4d58b"), 7.0, true
            )

        if dragging:
            draw_line(
                letter_positions[selected_indices[-1]],
                pointer_position,
                Color("#f4d58b"), 7.0, true
            )

    for i in range(letters.size()):
        var pos = letter_positions[i]
        var chosen = selected_indices.has(i)
        var color = Color("#d9bd82") if chosen else Color("#385b4b")

        draw_circle(pos, 32.0, color)
        draw_arc(pos, 32.0, 0, TAU, 48, Color("#f4e8bd"), 3.0)

        draw_string(font, pos + Vector2(-12, 10),
            letters[i], HORIZONTAL_ALIGNMENT_CENTER, 24, 25,
            Color.WHITE)

    draw_string(font, Vector2(0, h - 75),
        message, HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color.WHITE)

    draw_string(font, Vector2(0, h - 35),
        "Найдено слов: %d" % found_words.size(),
        HORIZONTAL_ALIGNMENT_CENTER, w, 17, Color("#d5d5c0"))


func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            start_selection(event.position)
        else:
            finish_selection()

    elif event is InputEventScreenDrag:
        update_selection(event.position)

    elif event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed:
                start_selection(event.position)
            else:
                finish_selection()

    elif event is InputEventMouseMotion and dragging:
        update_selection(event.position)


func start_selection(pos: Vector2) -> void:
    selected_indices.clear()
    current_word = ""
    dragging = true
    pointer_position = pos
    check_letter(pos)
    queue_redraw()


func update_selection(pos: Vector2) -> void:
    if not dragging:
        return

    pointer_position = pos
    check_letter(pos)
    queue_redraw()


func check_letter(pos: Vector2) -> void:
    for i in range(letter_positions.size()):
        if pos.distance_to(letter_positions[i]) < 42.0:
            if not selected_indices.has(i):
                selected_indices.append(i)
                current_word += letters[i]
            return


func finish_selection() -> void:
    if not dragging:
        return

    dragging = false

    if current_word in valid_words:
        if not found_words.has(current_word):
            found_words.append(current_word)
            coins += 10
            message = "Отлично! +10 монет"
        else:
            message = "Это слово уже найдено"
    else:
        message = "Попробуй другое слово"

    current_word = ""
    selected_indices.clear()

    save_progress()
    queue_redraw()


func save_progress() -> void:
    var data = {
        "save_version": 2,
        "coins": coins,
        "level": level,
        "found_words": found_words
    }

    var file = FileAccess.open("user://progress.json", FileAccess.WRITE)

    if file:
        file.store_string(JSON.stringify(data))


func load_progress() -> void:
    if not FileAccess.file_exists("user://progress.json"):
        return

    var file = FileAccess.open("user://progress.json", FileAccess.READ)

    if file:
        var data = JSON.parse_string(file.get_as_text())

        if data is Dictionary:
            coins = int(data.get("coins", 200))
            level = int(data.get("level", 1))

            # Однократное обновление старого тестового сохранения.
            if int(data.get("save_version", 0)) < 2:
                found_words.clear()
                save_progress()
            else:
                found_words.assign(data.get("found_words", []))
